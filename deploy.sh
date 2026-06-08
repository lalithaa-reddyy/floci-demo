#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "Starting Lambda deployment..."

# Configuration
REGION="us-east-1"

# Get actual IAM role ARN
echo "Retrieving IAM role ARN..."
ROLE_ARN=$(aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text 2>/dev/null)
if [ -z "$ROLE_ARN" ] || [ "$ROLE_ARN" = "None" ]; then
  echo "ERROR: lambda-role not found. Run init-scripts/01-setup.sh first"
  exit 1
fi
echo "Using role: $ROLE_ARN"

# Get SNS Topic ARN
echo "Retrieving SNS Topic ARN..."
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text 2>/dev/null || echo "")
if [ -z "$TOPIC_ARN" ] || [ "$TOPIC_ARN" = "None" ]; then
  echo "WARNING: SNS topic 'order-events' not found. Email notifications will not be sent."
  echo "Please run: bash init-scripts/01-setup.sh"
  TOPIC_ARN=""
else
  echo "Topic ARN: $TOPIC_ARN"
fi

# Deploy order-processor Lambda
echo ""
echo "================================"
echo "Deploying order-processor Lambda"
echo "================================"

cd lambdas/order_processor

echo "Creating deployment package..."
python -m pip install -r requirements.txt -t . --quiet 2>/dev/null || true

echo "Packaging handler..."
zip -r fn.zip fn.py > /dev/null 2>&1 || true

echo "Creating Lambda function..."
if [ ! -z "$TOPIC_ARN" ]; then
  aws lambda create-function \
    --function-name order-processor \
    --runtime python3.12 \
    --role "$ROLE_ARN" \
    --handler fn.handler \
    --zip-file fileb://fn.zip \
    --timeout 60 \
    --memory-size 256 \
    --environment Variables="{TOPIC_ARN=$TOPIC_ARN,TABLE_NAME=Orders,BUCKET_NAME=order-receipts,STREAM_NAME=order-stream}" \
    2>/dev/null || aws lambda update-function-configuration \
    --function-name order-processor \
    --environment Variables="{TOPIC_ARN=$TOPIC_ARN,TABLE_NAME=Orders,BUCKET_NAME=order-receipts,STREAM_NAME=order-stream}" \
    2>/dev/null || echo "Function already exists"
else
  aws lambda create-function \
    --function-name order-processor \
    --runtime python3.12 \
    --role "$ROLE_ARN" \
    --handler fn.handler \
    --zip-file fileb://fn.zip \
    --timeout 60 \
    --memory-size 256 \
    2>/dev/null || echo "Function already exists"
fi

echo "order-processor Lambda deployed successfully!"

cd ../..

# Deploy order-fulfillment Lambda
echo ""
echo "===================================="
echo "Deploying order-fulfillment Lambda"
echo "===================================="

cd lambdas/order_fulfillment

echo "Creating deployment package..."
python -m pip install -r requirements.txt -t . --quiet 2>/dev/null || true

echo "Packaging handler..."
zip -r fn.zip fn.py > /dev/null 2>&1 || true

echo "Creating Lambda function..."
if [ ! -z "$TOPIC_ARN" ]; then
  aws lambda create-function \
    --function-name order-fulfillment \
    --runtime python3.12 \
    --role "$ROLE_ARN" \
    --handler fn.handler \
    --zip-file fileb://fn.zip \
    --timeout 60 \
    --memory-size 256 \
    --environment Variables="{TOPIC_ARN=$TOPIC_ARN,TABLE_NAME=Orders,BUCKET_NAME=order-receipts,STREAM_NAME=order-stream}" \
    2>/dev/null || aws lambda update-function-configuration \
    --function-name order-fulfillment \
    --environment Variables="{TOPIC_ARN=$TOPIC_ARN,TABLE_NAME=Orders,BUCKET_NAME=order-receipts,STREAM_NAME=order-stream}" \
    2>/dev/null || echo "Function already exists"
else
  aws lambda create-function \
    --function-name order-fulfillment \
    --runtime python3.12 \
    --role "$ROLE_ARN" \
    --handler fn.handler \
    --zip-file fileb://fn.zip \
    --timeout 60 \
    --memory-size 256 \
    2>/dev/null || echo "Function already exists"
fi

echo "order-fulfillment Lambda deployed successfully!"

cd ../..

# Get Lambda ARN
echo ""
echo "======================================="
echo "Getting Lambda Function Details"
echo "======================================="
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text 2>/dev/null)
FULFILLMENT_ARN=$(aws lambda get-function --function-name order-fulfillment --query 'Configuration.FunctionArn' --output text 2>/dev/null)
echo "Processor ARN: $PROCESSOR_ARN"
echo "Fulfillment ARN: $FULFILLMENT_ARN"

# Create event source mapping (SQS -> Lambda)
echo ""
echo "======================================"
echo "Creating SQS Event Source Mapping"
echo "======================================"

QUEUE_URL="http://localhost:4566/000000000000/us-east-1/orders-queue"
QUEUE_ARN="arn:aws:sqs:us-east-1:000000000000:orders-queue"

echo "Queue URL: $QUEUE_URL"
echo "Queue ARN: $QUEUE_ARN"

aws lambda create-event-source-mapping \
  --event-source-arn "$QUEUE_ARN" \
  --function-name order-fulfillment \
  --batch-size 10 \
  2>/dev/null || echo "Event source mapping already exists"

echo "Event source mapping created successfully!"

# Create API Gateway
echo ""
echo "===================================="
echo "Creating API Gateway"
echo "===================================="

# Create HTTP API v2
API_ID=$(aws apigatewayv2 create-api \
  --name order-api \
  --protocol-type HTTP \
  --query 'ApiId' \
  --output text \
  2>/dev/null || aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null)

if [ -z "$API_ID" ] || [ "$API_ID" = "None" ]; then
  echo "ERROR: Failed to create or retrieve API Gateway"
  exit 1
fi

echo "API ID: $API_ID"

# Create integration
echo "Creating integration..."
INTEGRATION_ID=$(aws apigatewayv2 create-integration \
  --api-id "$API_ID" \
  --integration-type AWS_PROXY \
  --integration-method POST \
  --payload-format-version 2.0 \
  --target "$PROCESSOR_ARN" \
  --query 'IntegrationId' \
  --output text \
  2>/dev/null || echo "")

if [ -z "$INTEGRATION_ID" ] || [ "$INTEGRATION_ID" = "None" ]; then
  echo "Retrieving existing integration..."
  INTEGRATION_ID=$(aws apigatewayv2 get-integrations --api-id "$API_ID" --query 'Items[0].IntegrationId' --output text 2>/dev/null || echo "")
fi

if [ ! -z "$INTEGRATION_ID" ] && [ "$INTEGRATION_ID" != "None" ]; then
  echo "Integration ID: $INTEGRATION_ID"

  # Create route
  echo "Creating route..."
  aws apigatewayv2 create-route \
    --api-id "$API_ID" \
    --route-key "POST /order" \
    --target "integrations/$INTEGRATION_ID" \
    2>/dev/null || echo "Route already exists"

  # Create stage
  echo "Creating stage..."
  aws apigatewayv2 create-stage \
    --api-id "$API_ID" \
    --stage-name dev \
    --auto-deploy \
    2>/dev/null || echo "Stage already exists"

  echo "API Gateway configured successfully!"
  echo ""
  echo "Invoke URL: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
else
  echo "WARNING: Could not create/retrieve integration"
fi

echo ""
echo "================================"
echo "Deployment Complete!"
echo "================================"
echo ""
echo "Lambda Functions:"
echo "  - order-processor: $PROCESSOR_ARN"
echo "  - order-fulfillment: $FULFILLMENT_ARN"
echo ""
echo "AWS Services:"
echo "  - SQS Queue: orders-queue"
echo "  - DynamoDB Table: Orders"
echo "  - S3 Bucket: order-receipts"
echo "  - SNS Topic: order-events"
if [ ! -z "$TOPIC_ARN" ]; then
  echo "  - SNS Email Subscription: lreddy1@evoketechnologies.com"
fi
echo "  - Kinesis Stream: order-stream"
echo ""
echo "API Gateway:"
echo "  - API ID: $API_ID"
echo "  - Stage: dev"
echo "  - Route: POST /order"
echo ""
echo "Next step: Run ./test_pipeline.sh to test the pipeline"
