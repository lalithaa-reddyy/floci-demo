#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "=========================================="
echo "API GATEWAY SETUP - DEBUGGING"
echo "=========================================="

# Get Lambda ARN first
echo ""
echo "Getting Lambda ARN..."
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
if [ -z "$PROCESSOR_ARN" ]; then
  echo "ERROR: Could not get order-processor Lambda function"
  echo "Available functions:"
  aws lambda list-functions --query 'Functions[*].FunctionName' --output table
  exit 1
fi
echo "✓ Processor ARN: $PROCESSOR_ARN"

# Use REST API instead (more stable with LocalStack)
echo ""
echo "Creating REST API..."
REST_API_ID=$(aws apigateway create-rest-api \
  --name order-api \
  --description "Order Processing REST API" \
  --query 'id' \
  --output text 2>&1 || echo "FAILED")

if [ "$REST_API_ID" = "FAILED" ]; then
  echo "Trying to get existing API..."
  REST_API_ID=$(aws apigateway get-rest-apis --query 'items[0].id' --output text 2>&1)
fi

if [ -z "$REST_API_ID" ] || [ "$REST_API_ID" = "None" ]; then
  echo "ERROR: Could not create or retrieve REST API"
  echo "Available APIs:"
  aws apigateway get-rest-apis --query 'items[*].[id,name]' --output table
  exit 1
fi
echo "✓ REST API ID: $REST_API_ID"

# Get root resource
echo ""
echo "Getting root resource..."
ROOT_ID=$(aws apigateway get-resources \
  --rest-api-id "$REST_API_ID" \
  --query 'items[0].id' \
  --output text)
echo "✓ Root Resource ID: $ROOT_ID"

# Create /order resource
echo ""
echo "Creating /order resource..."
ORDER_RESOURCE_ID=$(aws apigateway create-resource \
  --rest-api-id "$REST_API_ID" \
  --parent-id "$ROOT_ID" \
  --path-part "order" \
  --query 'id' \
  --output text 2>&1 || aws apigateway get-resources --rest-api-id "$REST_API_ID" --query "items[?pathPart=='order'].id | [0]" --output text)

if [ -z "$ORDER_RESOURCE_ID" ] || [ "$ORDER_RESOURCE_ID" = "None" ]; then
  echo "ERROR: Could not create order resource"
  echo "Available resources:"
  aws apigateway get-resources --rest-api-id "$REST_API_ID" --query 'items[*].[id,pathPart]' --output table
  exit 1
fi
echo "✓ Order Resource ID: $ORDER_RESOURCE_ID"

# Create POST method
echo ""
echo "Creating POST method..."
aws apigateway put-method \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$ORDER_RESOURCE_ID" \
  --http-method POST \
  --type AWS_PROXY \
  --authorization-type NONE \
  2>&1 | grep -v "already exists" || true
echo "✓ POST method created/verified"

# Create method integration
echo ""
echo "Creating method integration with Lambda..."
aws apigateway put-integration \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$ORDER_RESOURCE_ID" \
  --http-method POST \
  --type AWS_PROXY \
  --integration-http-method POST \
  --uri "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/$PROCESSOR_ARN/invocations" \
  2>&1 | grep -v "already exists" || true
echo "✓ Integration created"

# Create deployment
echo ""
echo "Creating deployment to dev stage..."
DEPLOYMENT_ID=$(aws apigateway create-deployment \
  --rest-api-id "$REST_API_ID" \
  --stage-name dev \
  --query 'id' \
  --output text)
echo "✓ Deployment ID: $DEPLOYMENT_ID"

# Final summary
echo ""
echo "=========================================="
echo "✓ API GATEWAY SETUP COMPLETE"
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
