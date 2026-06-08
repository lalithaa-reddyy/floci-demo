#!/bin/bash
set -e

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo -e "${BLUE}=======================================${NC}"
echo -e "${BLUE}FLOCI ORDER PIPELINE - DEMO${NC}"
echo -e "${BLUE}=======================================${NC}"

# Step 1: Check prerequisites
echo -e "\n${YELLOW}Step 1: Checking prerequisites...${NC}"

if ! command -v podman &> /dev/null; then
    echo "ERROR: Podman not found. Please install Podman Desktop."
    exit 1
fi
echo -e "${GREEN}✓ Podman installed${NC}"

if ! command -v python &> /dev/null && ! command -v python3 &> /dev/null; then
    echo "ERROR: Python not found."
    exit 1
fi
echo -e "${GREEN}✓ Python installed${NC}"

if ! command -v curl &> /dev/null; then
    echo "ERROR: curl not found."
    exit 1
fi
echo -e "${GREEN}✓ curl installed${NC}"

# Step 2: Start Floci
echo -e "\n${YELLOW}Step 2: Starting Floci container...${NC}"

cd "$PROJECT_DIR"

# Check if Floci is already running
if podman ps | grep -q "floci"; then
    echo -e "${GREEN}✓ Floci already running${NC}"
else
    echo "Starting Floci..."
    podman-compose up -d
    sleep 5
    echo -e "${GREEN}✓ Floci started${NC}"
fi

# Verify Floci is responding
if curl -s http://localhost:4566 > /dev/null 2>&1; then
    echo -e "${GREEN}✓ Floci is responding on localhost:4566${NC}"
else
    echo "ERROR: Floci not responding"
    exit 1
fi

# Step 3: Set up AWS environment variables
echo -e "\n${YELLOW}Step 3: Configuring AWS credentials...${NC}"

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo -e "${GREEN}✓ AWS credentials configured${NC}"

# Step 4: Create AWS resources
echo -e "\n${YELLOW}Step 4: Creating AWS resources...${NC}"

python << 'PYSETUP'
import boto3
import sys

endpoint = 'http://localhost:4566'

# S3
s3 = boto3.client('s3', endpoint_url=endpoint, region_name='us-east-1')
try:
    s3.create_bucket(Bucket='order-receipts')
    print("  - S3 bucket created")
except:
    print("  - S3 bucket already exists")

# SQS
sqs = boto3.client('sqs', endpoint_url=endpoint, region_name='us-east-1')
try:
    sqs.create_queue(QueueName='orders-queue')
    print("  - SQS queue created")
except:
    print("  - SQS queue already exists")

# DynamoDB
dynamodb = boto3.client('dynamodb', endpoint_url=endpoint, region_name='us-east-1')
try:
    dynamodb.create_table(
        TableName='Orders',
        KeySchema=[{'AttributeName': 'orderId', 'KeyType': 'HASH'}],
        AttributeDefinitions=[{'AttributeName': 'orderId', 'AttributeType': 'S'}],
        BillingMode='PAY_PER_REQUEST'
    )
    print("  - DynamoDB table created")
except:
    print("  - DynamoDB table already exists")

# Kinesis
kinesis = boto3.client('kinesis', endpoint_url=endpoint, region_name='us-east-1')
try:
    kinesis.create_stream(StreamName='order-stream', ShardCount=1)
    print("  - Kinesis stream created")
except:
    print("  - Kinesis stream already exists")

# SNS
sns = boto3.client('sns', endpoint_url=endpoint, region_name='us-east-1')
try:
    sns.create_topic(Name='order-events')
    print("  - SNS topic created")
except:
    print("  - SNS topic already exists")

PYSETUP

echo -e "${GREEN}✓ AWS resources ready${NC}"

# Step 5: Install Python dependencies
echo -e "\n${YELLOW}Step 5: Installing Python dependencies...${NC}"

pip install -q flask boto3 requests 2>/dev/null || true
echo -e "${GREEN}✓ Dependencies installed${NC}"

# Step 6: Start Order Processor service
echo -e "\n${YELLOW}Step 6: Starting Order Processor service...${NC}"

# Kill any existing process on port 5001
lsof -ti :5001 | xargs kill -9 2>/dev/null || true

cd "$PROJECT_DIR/services"
python order_processor.py > /tmp/order_processor.log 2>&1 &
PROCESSOR_PID=$!
echo $PROCESSOR_PID > /tmp/processor.pid

sleep 3

# Verify service is running
if curl -s http://localhost:5001/health | grep -q "healthy"; then
    echo -e "${GREEN}✓ Order Processor running on port 5001${NC}"
else
    echo "ERROR: Order Processor failed to start"
    cat /tmp/order_processor.log
    exit 1
fi

# Step 7: Display demo information
echo -e "\n${BLUE}=======================================${NC}"
echo -e "${BLUE}DEMO READY!${NC}"
echo -e "${BLUE}=======================================${NC}"

echo -e "\n${GREEN}Services:${NC}"
echo "  - Floci (AWS Emulator): http://localhost:4566"
echo "  - Order Processor: http://localhost:5001"

echo -e "\n${GREEN}Test the pipeline:${NC}"
echo ""
echo "1. Submit an order:"
echo "   curl -X POST http://localhost:5001/order \\"
echo "     -H 'Content-Type: application/json' \\"
echo "     -d '{"
echo "       \"customerId\": \"CUST-001\","
echo "       \"items\": [{\"sku\": \"ITEM-A\", \"quantity\": 2, \"price\": 49.99}],"
echo "       \"shippingAddress\": \"123 Main St, Hyderabad\""
echo "     }'"
echo ""
echo "2. Check DynamoDB (after processing):"
echo "   python << 'PYCHECK'"
echo "   import boto3"
echo "   db = boto3.resource('dynamodb', endpoint_url='http://localhost:4566', region_name='us-east-1')"
echo "   items = db.Table('Orders').scan()['Items']"
echo "   for item in items:"
echo "       print(f\"Order: {item['orderId'][:8]}... Customer: {item['customerId']}\")"
echo "   PYCHECK"
echo ""
echo "3. Process orders (run this in another terminal):"
echo "   cd $PROJECT_DIR"
echo "   bash demo-worker.sh"

echo -e "\n${YELLOW}To stop the demo:${NC}"
echo "   kill $(cat /tmp/processor.pid)"
echo "   podman-compose down"

echo -e "\n${BLUE}=======================================${NC}"
