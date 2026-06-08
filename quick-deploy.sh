#!/bin/bash

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "Quick Deploy - Setting up API Gateway"
echo "======================================"

# Get or create API Gateway
echo "Getting/Creating API Gateway..."
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null || echo "")

if [ -z "$API_ID" ] || [ "$API_ID" = "None" ]; then
  echo "Creating new API Gateway..."
  API_ID=$(aws apigatewayv2 create-api \
    --name order-api \
    --protocol-type HTTP \
    --query 'ApiId' \
    --output text)
fi

echo "API ID: $API_ID"

# Get processor Lambda ARN
echo "Getting Lambda ARN..."
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text 2>/dev/null || echo "")

if [ -z "$PROCESSOR_ARN" ]; then
  echo "ERROR: order-processor Lambda not found"
  exit 1
fi

echo "Lambda ARN: $PROCESSOR_ARN"

# Get or create integration
echo "Setting up integration..."
INTEGRATION_ID=$(aws apigatewayv2 get-integrations --api-id "$API_ID" --query 'Items[0].IntegrationId' --output text 2>/dev/null || echo "")

if [ -z "$INTEGRATION_ID" ] || [ "$INTEGRATION_ID" = "None" ]; then
  echo "Creating new integration..."
  INTEGRATION_ID=$(aws apigatewayv2 create-integration \
    --api-id "$API_ID" \
    --integration-type AWS_PROXY \
    --integration-method POST \
    --payload-format-version 2.0 \
    --integration-uri "$PROCESSOR_ARN" \
    --query 'IntegrationId' \
    --output text 2>/dev/null || echo "")
fi

if [ ! -z "$INTEGRATION_ID" ] && [ "$INTEGRATION_ID" != "None" ]; then
  echo "Integration ID: $INTEGRATION_ID"

  # Update integration with Lambda URI
  aws apigatewayv2 update-integration \
    --api-id "$API_ID" \
    --integration-id "$INTEGRATION_ID" \
    --integration-uri "$PROCESSOR_ARN" 2>/dev/null || true

  # Get or create route
  ROUTE_ID=$(aws apigatewayv2 get-routes --api-id "$API_ID" --query "Items[?RouteKey=='POST /order'].RouteId" --output text 2>/dev/null || echo "")

  if [ -z "$ROUTE_ID" ] || [ "$ROUTE_ID" = "None" ]; then
    echo "Creating route..."
    aws apigatewayv2 create-route \
      --api-id "$API_ID" \
      --route-key "POST /order" \
      --target "integrations/$INTEGRATION_ID" 2>/dev/null || true
  fi

  # Get or create stage
  STAGE=$(aws apigatewayv2 get-stage --api-id "$API_ID" --stage-name dev --query 'StageName' --output text 2>/dev/null || echo "")

  if [ -z "$STAGE" ] || [ "$STAGE" = "None" ]; then
    echo "Creating stage..."
    aws apigatewayv2 create-stage \
      --api-id "$API_ID" \
      --stage-name dev \
      --auto-deploy 2>/dev/null || true
  fi
fi

echo ""
echo "Deployment Complete!"
echo "===================="
echo "API ID: $API_ID"
echo "API URL: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
echo ""
echo "Test with:"
echo "curl -X POST http://localhost:4566/restapis/$API_ID/dev/_user_request_/order \\"
echo "  -H 'Content-Type: application/json' \\"
echo "  -d '{\"customerId\":\"CUST-001\",\"items\":[{\"sku\":\"TEST\",\"quantity\":1,\"price\":99.99}],\"shippingAddress\":\"Test\"}'"
