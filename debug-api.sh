#!/bin/bash

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "============================================"
echo "Debugging API Gateway Configuration"
echo "============================================"

# Get API ID
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
echo ""
echo "API ID: $API_ID"

# List integrations
echo ""
echo "Current Integrations:"
aws apigatewayv2 get-integrations --api-id "$API_ID" --query 'Items[*].[IntegrationId,IntegrationType,IntegrationMethod,Target]' --output table

# Get Lambda function ARN
echo ""
echo "Lambda Function Details:"
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
echo "Processor ARN: $PROCESSOR_ARN"

# Get the existing integration ID
INTEGRATION_ID=$(aws apigatewayv2 get-integrations --api-id "$API_ID" --query 'Items[0].IntegrationId' --output text)
echo "Existing Integration ID: $INTEGRATION_ID"

# Try to update the existing integration with the Lambda URI
echo ""
echo "Updating existing integration with Lambda target..."
RESULT=$(aws apigatewayv2 update-integration \
  --api-id "$API_ID" \
  --integration-id "$INTEGRATION_ID" \
  --integration-uri "$PROCESSOR_ARN" \
  --output json 2>&1)

echo "Result:"
echo "$RESULT" | jq . 2>/dev/null || echo "$RESULT"

# Verify the update
echo ""
echo "Verifying integration after update:"
aws apigatewayv2 get-integration \
  --api-id "$API_ID" \
  --integration-id "$INTEGRATION_ID" \
  --query '[IntegrationId,IntegrationType,IntegrationUri,Target]' \
  --output text
