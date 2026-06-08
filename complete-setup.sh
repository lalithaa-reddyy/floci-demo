#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Set AWS credentials
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo -e "${CYAN}========================================${NC}"
echo -e "${CYAN}FLOCI ORDER PIPELINE - COMPLETE SETUP${NC}"
echo -e "${CYAN}========================================${NC}"

# ============ VERIFY FLOCI IS RUNNING ============
echo -e "\n${YELLOW}Step 1: Verifying Floci is running...${NC}"
if ! curl -s http://localhost:4566 > /dev/null; then
    echo -e "${RED}ERROR: Floci not running on port 4566${NC}"
    echo "Start Floci with: podman-compose up -d"
    exit 1
fi
echo -e "${GREEN}[OK] Floci is running${NC}"

# ============ CREATE AWS RESOURCES ============
echo -e "\n${YELLOW}Step 2: Creating AWS resources...${NC}"

# S3 Bucket
echo "  Creating S3 bucket..."
aws s3 mb s3://order-receipts 2>/dev/null || echo "  (bucket already exists)"

# SQS Queues
echo "  Creating SQS queue: orders-queue"
QUEUE_URL=$(aws sqs create-queue --queue-name orders-queue 2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin)['QueueUrl'])" 2>/dev/null || echo "http://localhost:4566/000000000000/us-east-1/orders-queue")
echo "  Queue URL: $QUEUE_URL"

# DynamoDB Table
echo "  Creating DynamoDB table: Orders"
aws dynamodb create-table \
  --table-name Orders \
  --attribute-definitions AttributeName=orderId,AttributeType=S \
  --key-schema AttributeName=orderId,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  2>/dev/null || echo "  (table already exists)"

# SNS Topic
echo "  Creating SNS topic: order-events"
aws sns create-topic --name order-events 2>/dev/null || echo "  (topic already exists)"

# Kinesis Stream
echo "  Creating Kinesis stream: order-stream"
aws kinesis create-stream \
  --stream-name order-stream \
  --shard-count 1 \
  2>/dev/null || echo "  (stream already exists)"

# IAM Role
echo "  Creating IAM role: lambda-role"
ROLE_ARN=$(aws iam create-role \
  --role-name lambda-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
          "Service": "lambda.amazonaws.com"
        },
        "Action": "sts:AssumeRole"
      }
    ]
  }' \
  2>/dev/null | python3 -c "import sys, json; print(json.load(sys.stdin)['Role']['Arn'])" 2>/dev/null || aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text)

echo "  Role ARN: $ROLE_ARN"

# Attach policy
aws iam put-role-policy \
  --role-name lambda-role \
  --policy-name lambda-policy \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Action": [
          "sqs:*",
          "dynamodb:*",
          "s3:*",
          "sns:*",
          "kinesis:*",
          "logs:*"
        ],
        "Resource": "*"
      }
    ]
  }' \
  2>/dev/null || echo "  (policy already attached)"

echo -e "${GREEN}[OK] AWS resources created${NC}"

# ============ PACKAGE LAMBDA FUNCTIONS ============
echo -e "\n${YELLOW}Step 3: Packaging Lambda functions...${NC}"

# order-processor
echo "  Packaging order-processor..."
cd lambdas/order_processor

# Clean old files
rm -f fn.zip
rm -rf boto3 botocore urllib3 s3transfer jmespath python_dateutil six awslambdaric aws_lambda_powertools typing_extensions bin __pycache__

# Install dependencies
pip install -r requirements.txt -t . --quiet --disable-pip-version-check 2>&1 | grep -v "WARNING\|notice" || true

# Create zip file
python3 << 'ZIPEOF'
import zipfile
import os

with zipfile.ZipFile('fn.zip', 'w', zipfile.ZIP_DEFLATED) as zf:
    for root, dirs, files in os.walk('.'):
        dirs[:] = [d for d in dirs if d not in ['__pycache__', '.git', '.pytest_cache']]
        for file in files:
            if file == 'fn.zip' or file.endswith('.pyc'):
                continue
            filepath = os.path.join(root, file)
            arcname = filepath.lstrip('./')
            try:
                zf.write(filepath, arcname=arcname)
            except:
                pass

size_mb = os.path.getsize('fn.zip') / (1024*1024)
print(f"Created fn.zip ({size_mb:.1f} MB)")
ZIPEOF

cd ../..
echo -e "${GREEN}[OK] order-processor packaged${NC}"

# order-fulfillment
echo "  Packaging order-fulfillment..."
cd lambdas/order_fulfillment

# Clean old files
rm -f fn.zip
rm -rf boto3 botocore urllib3 s3transfer jmespath python_dateutil six awslambdaric aws_lambda_powertools typing_extensions bin __pycache__

# Install dependencies
pip install -r requirements.txt -t . --quiet --disable-pip-version-check 2>&1 | grep -v "WARNING\|notice" || true

# Create zip file
python3 << 'ZIPEOF'
import zipfile
import os

with zipfile.ZipFile('fn.zip', 'w', zipfile.ZIP_DEFLATED) as zf:
    for root, dirs, files in os.walk('.'):
        dirs[:] = [d for d in dirs if d not in ['__pycache__', '.git', '.pytest_cache']]
        for file in files:
            if file == 'fn.zip' or file.endswith('.pyc'):
                continue
            filepath = os.path.join(root, file)
            arcname = filepath.lstrip('./')
            try:
                zf.write(filepath, arcname=arcname)
            except:
                pass

size_mb = os.path.getsize('fn.zip') / (1024*1024)
print(f"Created fn.zip ({size_mb:.1f} MB)")
ZIPEOF

cd ../..
echo -e "${GREEN}[OK] order-fulfillment packaged${NC}"

# ============ DEPLOY LAMBDA FUNCTIONS ============
echo -e "\n${YELLOW}Step 4: Deploying Lambda functions...${NC}"

# Deploy order-processor
echo "  Deploying order-processor..."
aws lambda delete-function --function-name order-processor --no-cli-pager 2>/dev/null || true
sleep 2

aws lambda create-function \
  --function-name order-processor \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://lambdas/order_processor/fn.zip \
  --timeout 60 \
  --memory-size 256 \
  > /dev/null 2>&1

echo -e "${GREEN}[OK] order-processor deployed${NC}"

# Deploy order-fulfillment
echo "  Deploying order-fulfillment..."
aws lambda delete-function --function-name order-fulfillment --no-cli-pager 2>/dev/null || true
sleep 2

aws lambda create-function \
  --function-name order-fulfillment \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://lambdas/order_fulfillment/fn.zip \
  --timeout 60 \
  --memory-size 256 \
  > /dev/null 2>&1

echo -e "${GREEN}[OK] order-fulfillment deployed${NC}"

# ============ CREATE EVENT SOURCE MAPPING ============
echo -e "\n${YELLOW}Step 5: Creating event source mapping...${NC}"

QUEUE_URL="http://localhost:4566/000000000000/us-east-1/orders-queue"
QUEUE_ARN=$(aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names QueueArn --query 'Attributes.QueueArn' --output text 2>/dev/null || echo "arn:aws:sqs:us-east-1:000000000000:orders-queue")

# Delete old mapping if exists
aws lambda list-event-source-mappings --query 'EventSourceMappings[?FunctionName==`order-fulfillment`].UUID' --output text 2>/dev/null | while read UUID; do
  if [ ! -z "$UUID" ] && [ "$UUID" != "None" ]; then
    aws lambda delete-event-source-mapping --uuid "$UUID" 2>/dev/null || true
  fi
done

sleep 2

# Create new mapping
aws lambda create-event-source-mapping \
  --event-source-arn "$QUEUE_ARN" \
  --function-name order-fulfillment \
  --batch-size 10 \
  > /dev/null 2>&1

echo -e "${GREEN}[OK] Event source mapping created${NC}"

# ============ CREATE API GATEWAY ============
echo -e "\n${YELLOW}Step 6: Creating API Gateway...${NC}"

# Delete old API if exists
OLD_API_ID=$(aws apigatewayv2 get-apis --query "Items[?Name=='order-api'].ApiId" --output text 2>/dev/null || echo "")
if [ ! -z "$OLD_API_ID" ] && [ "$OLD_API_ID" != "None" ]; then
  aws apigatewayv2 delete-api --api-id "$OLD_API_ID" 2>/dev/null || true
  sleep 2
fi

# Create API
API_ID=$(aws apigatewayv2 create-api \
  --name order-api \
  --protocol-type HTTP \
  --query 'ApiId' \
  --output text \
  2>/dev/null || echo "api-001")

echo "  API ID: $API_ID"

# Get processor ARN
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
echo "  Processor ARN: $PROCESSOR_ARN"

# Create integration
INTEGRATION_ID=$(aws apigatewayv2 create-integration \
  --api-id "$API_ID" \
  --integration-type AWS_PROXY \
  --integration-method POST \
  --payload-format-version 2.0 \
  --query 'IntegrationId' \
  --output text \
  2>/dev/null || echo "")

if [ ! -z "$INTEGRATION_ID" ]; then
  echo "  Integration ID: $INTEGRATION_ID"

  # Create route
  aws apigatewayv2 create-route \
    --api-id "$API_ID" \
    --route-key "POST /order" \
    --target "integrations/$INTEGRATION_ID" \
    > /dev/null 2>&1

  # Create stage
  aws apigatewayv2 create-stage \
    --api-id "$API_ID" \
    --stage-name dev \
    --auto-deploy \
    > /dev/null 2>&1

  echo -e "${GREEN}[OK] API Gateway created${NC}"
else
  echo -e "${YELLOW}[WARN] API Gateway creation skipped (Floci limitation)${NC}"
  echo "      Use SQS direct messaging to test instead"
fi

# ============ VERIFICATION ============
echo -e "\n${YELLOW}Step 7: Verification${NC}"

echo ""
echo "Lambda Functions:"
aws lambda list-functions --query 'Functions[].FunctionName' --output text

echo ""
echo "DynamoDB Tables:"
aws dynamodb list-tables --query 'TableNames' --output text

echo ""
echo "Event Source Mappings:"
aws lambda list-event-source-mappings --query 'EventSourceMappings[].FunctionName' --output text

echo ""
echo "S3 Buckets:"
aws s3 ls | awk '{print $3}'

echo ""
echo "Kinesis Streams:"
aws kinesis list-streams --query 'StreamNames' --output text

echo ""
echo "SNS Topics:"
aws sns list-topics --query 'Topics[].TopicArn' --output text

# ============ SUMMARY ============
echo ""
echo -e "${CYAN}========================================${NC}"
echo -e "${GREEN}SETUP COMPLETE!${NC}"
echo -e "${CYAN}========================================${NC}"

echo ""
echo -e "${GREEN}All services are ready:${NC}"
echo "  ✓ Floci container running"
echo "  ✓ Lambda functions deployed"
echo "  ✓ AWS resources created"
echo "  ✓ Event source mapping configured"
echo ""

echo -e "${YELLOW}Next: Send a test order${NC}"
echo ""
echo "Run this command in a NEW terminal:"
echo ""
echo "export AWS_ACCESS_KEY_ID=test"
echo "export AWS_SECRET_ACCESS_KEY=test"
echo "export AWS_DEFAULT_REGION=us-east-1"
echo "export AWS_ENDPOINT_URL=http://localhost:4566"
echo ""
echo "bash test_pipeline.sh"
echo ""

echo -e "${YELLOW}OR test directly with SQS:${NC}"
echo ""
echo "export AWS_ACCESS_KEY_ID=test"
echo "export AWS_SECRET_ACCESS_KEY=test"
echo "export AWS_DEFAULT_REGION=us-east-1"
echo "export AWS_ENDPOINT_URL=http://localhost:4566"
echo ""
echo "QUEUE_URL='http://localhost:4566/000000000000/us-east-1/orders-queue'"
echo ""
echo "aws sqs send-message --queue-url \"\$QUEUE_URL\" --message-body '{"
echo "  \"orderId\": \"test-001\","
echo "  \"customerId\": \"CUST-001\","
echo "  \"items\": [{\"sku\": \"ITEM-A\", \"quantity\": 2, \"price\": 49.99}],"
echo "  \"totalAmount\": 99.98,"
echo "  \"shippingAddress\": \"123 Main St\","
echo "  \"status\": \"RECEIVED\","
echo "  \"timestamp\": \"2026-05-29T18:00:00Z\""
echo "}'"
echo ""
echo "sleep 10"
echo ""
echo "aws dynamodb scan --table-name Orders"
echo "aws s3 ls s3://order-receipts/"
echo ""
