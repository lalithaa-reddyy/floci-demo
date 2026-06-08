#!/bin/bash
set -e

# Set environment variables inline for all commands
AWS_VARS="AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_ENDPOINT_URL=http://localhost:4566"

echo "=========================================="
echo "FLOCI PIPELINE - FIXED SETUP"
echo "=========================================="

# Step 1: Verify Floci
echo ""
echo "Step 1: Checking Floci..."
if ! curl -s http://localhost:4566 > /dev/null 2>&1; then
  echo "ERROR: Floci not running on localhost:4566"
  exit 1
fi
echo "✓ Floci is running"

# Step 2: Create AWS Resources
echo ""
echo "Step 2: Creating AWS resources..."

echo "  Creating S3 bucket..."
env $AWS_VARS aws s3 mb s3://order-receipts 2>/dev/null || echo "    (bucket may already exist)"

echo "  Creating SQS queues..."
QUEUE_URL=$(env $AWS_VARS aws sqs create-queue --queue-name orders-queue --query 'QueueUrl' --output text 2>/dev/null || echo "http://localhost:4566/000000000000/us-east-1/orders-queue")
echo "    Orders queue: $QUEUE_URL"

RECEIPTS_QUEUE_URL=$(env $AWS_VARS aws sqs create-queue --queue-name receipts-queue --query 'QueueUrl' --output text 2>/dev/null || echo "http://localhost:4566/000000000000/us-east-1/receipts-queue")
echo "    Receipts queue: $RECEIPTS_QUEUE_URL"

echo "  Creating SNS topic..."
TOPIC_ARN=$(env $AWS_VARS aws sns create-topic --name order-events --query 'TopicArn' --output text 2>/dev/null || echo "arn:aws:sns:us-east-1:000000000000:order-events")
echo "    Topic ARN: $TOPIC_ARN"

echo "  Creating Kinesis stream..."
env $AWS_VARS aws kinesis create-stream --stream-name order-stream --shard-count 1 2>/dev/null || echo "    (stream may already exist)"

echo "  Creating DynamoDB table..."
env $AWS_VARS aws dynamodb create-table \
  --table-name Orders \
  --attribute-definitions AttributeName=orderId,AttributeType=S \
  --key-schema AttributeName=orderId,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST 2>/dev/null || echo "    (table may already exist)"

sleep 1

echo "  Creating IAM role..."
env $AWS_VARS aws iam create-role \
  --role-name lambda-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Principal": {"Service": "lambda.amazonaws.com"},
      "Action": "sts:AssumeRole"
    }]
  }' 2>/dev/null || echo "    (role may already exist)"

env $AWS_VARS aws iam put-role-policy \
  --role-name lambda-role \
  --policy-name lambda-policy \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Action": [
        "sqs:*", "dynamodb:*", "s3:*", "sns:*", "kinesis:*",
        "logs:*"
      ],
      "Resource": "*"
    }]
  }' 2>/dev/null || echo "    (policy may already exist)"

echo "✓ AWS resources created"

# Step 3: Get IAM Role
echo ""
echo "Step 3: Getting IAM role..."
ROLE_ARN=$(env $AWS_VARS aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text)
echo "✓ Role ARN: $ROLE_ARN"

# Step 4: Deploy Lambda Functions
echo ""
echo "Step 4: Deploying Lambda functions..."

if [ ! -d "lambdas/order_processor" ]; then
  echo "ERROR: lambdas/order_processor directory not found"
  exit 1
fi

# Deploy order-processor
echo "  Deploying order-processor..."
cd lambdas/order_processor
rm -f fn.zip 2>/dev/null || true

# Create zip using Python
if [ -f "fn.py" ]; then
  python3 << 'PYZIPSCRIPT'
import zipfile
import os

with zipfile.ZipFile('fn.zip', 'w', zipfile.ZIP_DEFLATED) as zf:
    zf.write('fn.py', 'fn.py')
    for root, dirs, files in os.walk('.'):
        dirs[:] = [d for d in dirs if d not in ['__pycache__', '.git', '.pytest_cache', '__pycache__']]
        for file in files:
            if file.endswith(('.py', '.txt', '.json')) and not file.startswith('.'):
                filepath = os.path.join(root, file)
                zf.write(filepath, filepath.lstrip('./'))
print("Zip created")
PYZIPSCRIPT
fi

if [ ! -f "fn.zip" ] || [ ! -s "fn.zip" ]; then
  echo "    ERROR: Could not create fn.zip for order_processor"
  exit 1
fi

env $AWS_VARS aws lambda update-function-code \
  --function-name order-processor \
  --zip-file fileb://fn.zip > /dev/null 2>&1 || \
env $AWS_VARS aws lambda create-function \
  --function-name order-processor \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 > /dev/null 2>&1

sleep 1
cd ../..
echo "  ✓ order-processor deployed"

# Deploy order-fulfillment
echo "  Deploying order-fulfillment..."
cd lambdas/order_fulfillment
rm -f fn.zip 2>/dev/null || true

# Create zip using Python
if [ -f "fn.py" ]; then
  python3 << 'PYZIPSCRIPT'
import zipfile
import os

with zipfile.ZipFile('fn.zip', 'w', zipfile.ZIP_DEFLATED) as zf:
    zf.write('fn.py', 'fn.py')
    for root, dirs, files in os.walk('.'):
        dirs[:] = [d for d in dirs if d not in ['__pycache__', '.git', '.pytest_cache', '__pycache__']]
        for file in files:
            if file.endswith(('.py', '.txt', '.json')) and not file.startswith('.'):
                filepath = os.path.join(root, file)
                zf.write(filepath, filepath.lstrip('./'))
print("Zip created")
PYZIPSCRIPT
fi

if [ ! -f "fn.zip" ] || [ ! -s "fn.zip" ]; then
  echo "    ERROR: Could not create fn.zip for order_fulfillment"
  exit 1
fi

env $AWS_VARS aws lambda update-function-code \
  --function-name order-fulfillment \
  --zip-file fileb://fn.zip > /dev/null 2>&1 || \
env $AWS_VARS aws lambda create-function \
  --function-name order-fulfillment \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 > /dev/null 2>&1

sleep 1
cd ../..
echo "  ✓ order-fulfillment deployed"

# Step 5: Verify Lambdas
echo ""
echo "Step 5: Verifying Lambda functions..."
PROCESSOR_ARN=$(env $AWS_VARS aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
FULFILLMENT_ARN=$(env $AWS_VARS aws lambda get-function --function-name order-fulfillment --query 'Configuration.FunctionArn' --output text)
echo "✓ Processor: $PROCESSOR_ARN"
echo "✓ Fulfillment: $FULFILLMENT_ARN"

# Step 6: Create API Gateway
echo ""
echo "Step 6: Setting up REST API Gateway..."

echo "  Creating REST API..."
REST_API_ID=$(env $AWS_VARS aws apigateway create-rest-api \
  --name order-api \
  --description "Order Processing REST API" \
  --query 'id' \
  --output text 2>/dev/null || env $AWS_VARS aws apigateway get-rest-apis --query 'items[0].id' --output text 2>/dev/null)

if [ -z "$REST_API_ID" ] || [ "$REST_API_ID" = "None" ]; then
  echo "ERROR: Failed to create/get REST API"
  env $AWS_VARS aws apigateway get-rest-apis --query 'items' --output table || true
  exit 1
fi
echo "  ✓ REST API ID: $REST_API_ID"

# Get root resource
echo "  Getting root resource..."
ROOT_ID=$(env $AWS_VARS aws apigateway get-resources \
  --rest-api-id "$REST_API_ID" \
  --query 'items[0].id' \
  --output text)
echo "  ✓ Root ID: $ROOT_ID"

# Create /order resource
echo "  Creating /order resource..."
ORDER_RESOURCE_ID=$(env $AWS_VARS aws apigateway create-resource \
  --rest-api-id "$REST_API_ID" \
  --parent-id "$ROOT_ID" \
  --path-part "order" \
  --query 'id' \
  --output text 2>/dev/null || env $AWS_VARS aws apigateway get-resources --rest-api-id "$REST_API_ID" --query "items[?pathPart=='order'].id | [0]" --output text)

if [ -z "$ORDER_RESOURCE_ID" ] || [ "$ORDER_RESOURCE_ID" = "None" ]; then
  echo "ERROR: Failed to create order resource"
  exit 1
fi
echo "  ✓ Order Resource ID: $ORDER_RESOURCE_ID"

# Create POST method
echo "  Creating POST method..."
env $AWS_VARS aws apigateway put-method \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$ORDER_RESOURCE_ID" \
  --http-method POST \
  --type AWS_PROXY \
  --authorization-type NONE 2>/dev/null || echo "    (method may already exist)"

# Create integration
echo "  Creating Lambda integration..."
env $AWS_VARS aws apigateway put-integration \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$ORDER_RESOURCE_ID" \
  --http-method POST \
  --type AWS_PROXY \
  --integration-http-method POST \
  --uri "$PROCESSOR_ARN" 2>/dev/null || echo "    (integration may already exist)"

# Deploy to stage
echo "  Creating dev stage..."
DEPLOYMENT_ID=$(env $AWS_VARS aws apigateway create-deployment \
  --rest-api-id "$REST_API_ID" \
  --stage-name dev \
  --query 'id' \
  --output text)
echo "  ✓ Deployment ID: $DEPLOYMENT_ID"

# Final summary
echo ""
echo "=========================================="
echo "✓ SETUP COMPLETE"
echo "=========================================="
echo ""
echo "REST API Details:"
echo "  ID: $REST_API_ID"
echo "  Endpoint: http://localhost:4566/restapis/$REST_API_ID/dev/_user_request_/order"
echo ""
echo "Test command:"
echo "  curl -X POST http://localhost:4566/restapis/$REST_API_ID/dev/_user_request_/order \\"
echo "    -H 'Content-Type: application/json' \\"
echo "    -d '{\"customerId\":\"CUST-001\",\"items\":[{\"sku\":\"TEST\",\"quantity\":1,\"price\":99.99}],\"shippingAddress\":\"Test\"}'"
echo ""
