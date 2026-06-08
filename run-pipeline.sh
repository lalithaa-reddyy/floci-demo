#!/bin/bash
set -e

# Set ALL environment variables in this script
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "=================================================="
echo "FLOCI ORDER PROCESSING PIPELINE - FULL SETUP"
echo "=================================================="

# 1. Verify Floci
echo ""
echo "[1/7] Verifying Floci..."
if ! curl -s http://localhost:4566 > /dev/null; then
  echo "ERROR: Floci not responding on localhost:4566"
  exit 1
fi
echo "✓ Floci is running"

# 2. Setup AWS Resources
echo ""
echo "[2/7] Setting up AWS resources..."
bash init-scripts/01-setup.sh > /dev/null 2>&1
echo "✓ AWS resources ready"

# 3. Get Role ARN
echo ""
echo "[3/7] Getting IAM role..."
ROLE_ARN=$(aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text)
echo "✓ Role ARN: $ROLE_ARN"

# 4. Deploy Lambda Functions
echo ""
echo "[4/7] Deploying Lambda functions..."

# Deploy order-processor
cd lambdas/order_processor
python -m pip install -r requirements.txt -t . --quiet 2>/dev/null || true
zip -rq fn.zip fn.py 2>/dev/null || true
aws lambda update-function-code \
  --function-name order-processor \
  --zip-file fileb://fn.zip 2>/dev/null || \
aws lambda create-function \
  --function-name order-processor \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 > /dev/null 2>&1
cd ../..

# Deploy order-fulfillment
cd lambdas/order_fulfillment
python -m pip install -r requirements.txt -t . --quiet 2>/dev/null || true
zip -rq fn.zip fn.py 2>/dev/null || true
aws lambda update-function-code \
  --function-name order-fulfillment \
  --zip-file fileb://fn.zip 2>/dev/null || \
aws lambda create-function \
  --function-name order-fulfillment \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 > /dev/null 2>&1
cd ../..

echo "✓ Lambda functions deployed"

# 5. Verify Lambda exists
echo ""
echo "[5/7] Verifying Lambda functions..."
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
FULFILLMENT_ARN=$(aws lambda get-function --function-name order-fulfillment --query 'Configuration.FunctionArn' --output text)
echo "✓ Processor: $PROCESSOR_ARN"
echo "✓ Fulfillment: $FULFILLMENT_ARN"

# 6. Setup Event Source Mapping
echo ""
echo "[6/7] Setting up event source mapping..."
QUEUE_ARN=$(aws sqs get-queue-attributes \
  --queue-url "http://localhost:4566/000000000000/us-east-1/orders-queue" \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' \
  --output text)

aws lambda create-event-source-mapping \
  --event-source-arn "$QUEUE_ARN" \
  --function-name order-fulfillment \
  --batch-size 10 > /dev/null 2>&1 || true

echo "✓ Event source mapping configured"

# 7. Setup API Gateway
echo ""
echo "[7/7] Setting up API Gateway..."

# Get or create API
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null || echo "")
if [ -z "$API_ID" ] || [ "$API_ID" = "None" ]; then
  API_ID=$(aws apigatewayv2 create-api \
    --name order-api \
    --protocol-type HTTP \
    --query 'ApiId' \
    --output text)
fi

# Create integration
INTEGRATION_ID=$(aws apigatewayv2 create-integration \
  --api-id "$API_ID" \
  --integration-type AWS_PROXY \
  --integration-method POST \
  --payload-format-version 2.0 \
  --integration-uri "$PROCESSOR_ARN" \
  --query 'IntegrationId' \
  --output text 2>/dev/null || echo "")

# If integration creation failed, try to get existing one
if [ -z "$INTEGRATION_ID" ] || [ "$INTEGRATION_ID" = "None" ]; then
  INTEGRATION_ID=$(aws apigatewayv2 get-integrations --api-id "$API_ID" --query 'Items[0].IntegrationId' --output text 2>/dev/null || echo "")

  # If no integration exists, create one differently
  if [ -z "$INTEGRATION_ID" ] || [ "$INTEGRATION_ID" = "None" ]; then
    echo "ERROR: Could not create or retrieve integration"
    exit 1
  fi
fi

# Create route
aws apigatewayv2 create-route \
  --api-id "$API_ID" \
  --route-key "POST /order" \
  --target "integrations/$INTEGRATION_ID" > /dev/null 2>&1 || true

# Create stage
aws apigatewayv2 create-stage \
  --api-id "$API_ID" \
  --stage-name dev \
  --auto-deploy > /dev/null 2>&1 || true

echo "✓ API Gateway configured"

# Final Summary
echo ""
echo "=================================================="
echo "✓ PIPELINE READY"
echo "=================================================="
echo ""
echo "API Gateway:"
echo "  ID: $API_ID"
echo "  URL: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
echo ""
echo "Test with:"
echo "  curl -X POST http://localhost:4566/restapis/$API_ID/dev/_user_request_/order \\"
echo "    -H 'Content-Type: application/json' \\"
echo "    -d '{\"customerId\":\"CUST-001\",\"items\":[{\"sku\":\"TEST\",\"quantity\":1,\"price\":99.99}],\"shippingAddress\":\"Test\"}'"
echo ""
echo "Or run comprehensive tests:"
echo "  bash test_pipeline.sh"
echo ""
