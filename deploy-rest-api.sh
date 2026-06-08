#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "Creating REST API (Alternative to HTTP API v2)"
echo "================================================"

# Get Lambda ARN
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
echo "Lambda ARN: $PROCESSOR_ARN"

# Create REST API
echo ""
echo "Creating REST API..."
REST_API_ID=$(aws apigateway create-rest-api \
  --name order-rest-api \
  --description "Order Processing REST API" \
  --query 'id' \
  --output text \
  2>/dev/null || aws apigateway get-rest-apis --query 'items[0].id' --output text)

echo "REST API ID: $REST_API_ID"

# Get root resource
ROOT_ID=$(aws apigateway get-resources \
  --rest-api-id "$REST_API_ID" \
  --query 'items[0].id' \
  --output text)

echo "Root Resource ID: $ROOT_ID"

# Create /order resource
ORDER_RESOURCE_ID=$(aws apigateway create-resource \
  --rest-api-id "$REST_API_ID" \
  --parent-id "$ROOT_ID" \
  --path-part "order" \
  --query 'id' \
  --output text \
  2>/dev/null || aws apigateway get-resources --rest-api-id "$REST_API_ID" --query "items[?pathPart=='order'].id" --output text | head -1)

echo "Order Resource ID: $ORDER_RESOURCE_ID"

# Create POST method
echo ""
echo "Creating POST method..."
aws apigateway put-method \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$ORDER_RESOURCE_ID" \
  --http-method POST \
  --type AWS_PROXY \
  --authorization-type NONE \
  --request-parameters {} \
  2>/dev/null || echo "Method already exists"

# Create method integration
echo "Creating method integration..."
aws apigateway put-integration \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$ORDER_RESOURCE_ID" \
  --http-method POST \
  --type AWS_PROXY \
  --integration-http-method POST \
  --uri "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/$PROCESSOR_ARN/invocations" \
  2>/dev/null || echo "Integration already exists"

# Create deployment
echo ""
echo "Creating deployment..."
DEPLOYMENT_ID=$(aws apigateway create-deployment \
  --rest-api-id "$REST_API_ID" \
  --stage-name dev \
  --query 'id' \
  --output text)

echo "Deployment ID: $DEPLOYMENT_ID"

echo ""
echo "REST API Created Successfully!"
echo "=============================="
echo "REST API ID: $REST_API_ID"
echo "Invoke URL: http://localhost:4566/restapis/$REST_API_ID/dev/_user_request_/order"
