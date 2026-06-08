#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "============================================"
echo "Full Pipeline Setup"
echo "============================================"

# Step 1: Verify Floci is running
echo ""
echo "Step 1: Verifying Floci..."
if ! curl -s http://localhost:4566 > /dev/null; then
  echo "ERROR: Floci is not running on localhost:4566"
  exit 1
fi
echo "✓ Floci is running"

# Step 2: Get IAM Role
echo ""
echo "Step 2: Getting IAM Role..."
ROLE_ARN=$(aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text 2>/dev/null || echo "")
if [ -z "$ROLE_ARN" ]; then
  echo "ERROR: lambda-role not found. Run init-scripts/01-setup.sh first"
  exit 1
fi
echo "Role ARN: $ROLE_ARN"

# Step 3: Deploy Lambda Functions
echo ""
echo "Step 3: Deploying Lambda Functions..."

cd lambdas/order_processor
echo "Installing dependencies for order-processor..."
python -m pip install -r requirements.txt -t . --quiet 2>/dev/null || true
echo "Packaging order-processor..."
zip -r fn.zip fn.py > /dev/null 2>&1 || true
echo "Creating order-processor function..."
aws lambda create-function \
  --function-name order-processor \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 \
  2>/dev/null || echo "order-processor already exists"
cd ../..

cd lambdas/order_fulfillment
echo "Installing dependencies for order-fulfillment..."
python -m pip install -r requirements.txt -t . --quiet 2>/dev/null || true
echo "Packaging order-fulfillment..."
zip -r fn.zip fn.py > /dev/null 2>&1 || true
echo "Creating order-fulfillment function..."
aws lambda create-function \
  --function-name order-fulfillment \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 \
  2>/dev/null || echo "order-fulfillment already exists"
cd ../..

echo "✓ Lambda functions deployed"

# Step 4: Create Event Source Mapping
echo ""
echo "Step 4: Setting up Event Source Mapping..."
QUEUE_ARN="arn:aws:sqs:us-east-1:000000000000:orders-queue"
aws lambda create-event-source-mapping \
  --event-source-arn "$QUEUE_ARN" \
  --function-name order-fulfillment \
  --batch-size 10 \
  2>/dev/null || echo "Event source mapping already exists"
echo "✓ Event source mapping configured"

# Step 5: Setup API Gateway
echo ""
echo "Step 5: Setting up API Gateway..."

# Get Lambda ARN
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
echo "Processor ARN: $PROCESSOR_ARN"

# Get or create API
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null || echo "")
if [ -z "$API_ID" ] || [ "$API_ID" = "None" ]; then
  API_ID=$(aws apigatewayv2 create-api \
    --name order-api \
    --protocol-type HTTP \
    --query 'ApiId' \
    --output text)
  echo "Created API: $API_ID"
else
  echo "Using existing API: $API_ID"
fi

# Get or create integration
INTEGRATION_ID=$(aws apigatewayv2 get-integrations --api-id "$API_ID" --query 'Items[0].IntegrationId' --output text 2>/dev/null || echo "")
if [ -z "$INTEGRATION_ID" ] || [ "$INTEGRATION_ID" = "None" ]; then
  INTEGRATION_ID=$(aws apigatewayv2 create-integration \
    --api-id "$API_ID" \
    --integration-type AWS_PROXY \
    --integration-method POST \
    --payload-format-version 2.0 \
    --integration-uri "$PROCESSOR_ARN" \
    --query 'IntegrationId' \
    --output text)
  echo "Created Integration: $INTEGRATION_ID"
else
  echo "Using existing Integration: $INTEGRATION_ID"
  # Update it to ensure Lambda URI is set
  aws apigatewayv2 update-integration \
    --api-id "$API_ID" \
    --integration-id "$INTEGRATION_ID" \
    --integration-uri "$PROCESSOR_ARN" > /dev/null 2>&1 || true
fi

# Get or create route
ROUTE_ID=$(aws apigatewayv2 get-routes --api-id "$API_ID" --query "Items[?RouteKey=='POST /order'].RouteId" --output text 2>/dev/null || echo "")
if [ -z "$ROUTE_ID" ] || [ "$ROUTE_ID" = "None" ]; then
  aws apigatewayv2 create-route \
    --api-id "$API_ID" \
    --route-key "POST /order" \
    --target "integrations/$INTEGRATION_ID" > /dev/null 2>&1
  echo "Created Route: POST /order"
else
  echo "Route already exists: POST /order"
fi

# Get or create stage
STAGE=$(aws apigatewayv2 get-stage --api-id "$API_ID" --stage-name dev --query 'StageName' --output text 2>/dev/null || echo "")
if [ -z "$STAGE" ] || [ "$STAGE" = "None" ]; then
  aws apigatewayv2 create-stage \
    --api-id "$API_ID" \
    --stage-name dev \
    --auto-deploy > /dev/null 2>&1
  echo "Created Stage: dev"
else
  echo "Stage already exists: dev"
fi

echo "✓ API Gateway configured"

# Step 6: Summary
echo ""
echo "============================================"
echo "Setup Complete!"
echo "============================================"
echo ""
echo "API Details:"
echo "  API ID: $API_ID"
echo "  URL: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
echo ""
echo "Test the pipeline:"
echo "  bash test_pipeline.sh"
echo ""
echo "Or manually send a test order:"
echo "  curl -X POST http://localhost:4566/restapis/$API_ID/dev/_user_request_/order \\"
echo "    -H 'Content-Type: application/json' \\"
echo "    -d '{\"customerId\":\"CUST-001\",\"items\":[{\"sku\":\"TEST\",\"quantity\":1,\"price\":99.99}],\"shippingAddress\":\"Test\"}'"
