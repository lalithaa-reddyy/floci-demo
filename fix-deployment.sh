#!/bin/bash
set -e

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "========================================="
echo "FLOCI PIPELINE - COMPLETE DEPLOYMENT"
echo "========================================="

ROLE_ARN=$(aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text)
echo "Role ARN: $ROLE_ARN"

echo ""
echo "========================================="
echo "DEPLOYING: order-processor"
echo "========================================="

cd lambdas/order_processor
rm -f fn.zip
rm -rf boto3 botocore urllib3 s3transfer jmespath python_dateutil six awslambdaric aws_lambda_powertools typing_extensions

echo "Installing dependencies..."
pip install -r requirements.txt -t . --quiet --no-warn-script-location

echo "Creating deployment package..."
zip -r fn.zip fn.py > /dev/null 2>&1

aws lambda delete-function --function-name order-processor --no-cli-pager 2>/dev/null || true
sleep 2

echo "Creating Lambda function..."
aws lambda create-function \
  --function-name order-processor \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 > /dev/null 2>&1

echo "✓ order-processor deployed"
cd ../..

echo ""
echo "========================================="
echo "DEPLOYING: order-fulfillment"
echo "========================================="

cd lambdas/order_fulfillment
rm -f fn.zip
rm -rf boto3 botocore urllib3 s3transfer jmespath python_dateutil six awslambdaric aws_lambda_powertools typing_extensions

echo "Installing dependencies..."
pip install -r requirements.txt -t . --quiet --no-warn-script-location

echo "Creating deployment package..."
zip -r fn.zip fn.py > /dev/null 2>&1

aws lambda delete-function --function-name order-fulfillment --no-cli-pager 2>/dev/null || true
sleep 2

echo "Creating Lambda function..."
aws lambda create-function \
  --function-name order-fulfillment \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 > /dev/null 2>&1

echo "✓ order-fulfillment deployed"
cd ../..

echo ""
echo "========================================="
echo "CREATING: Event Source Mapping"
echo "========================================="

QUEUE_URL="http://localhost:4566/000000000000/us-east-1/orders-queue"
QUEUE_ARN=$(aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names QueueArn --query 'Attributes.QueueArn' --output text)

aws lambda list-event-source-mappings --query 'EventSourceMappings[?FunctionName==`order-fulfillment`].UUID' --output text | while read UUID; do
  if [ ! -z "$UUID" ] && [ "$UUID" != "None" ]; then
    aws lambda delete-event-source-mapping --uuid "$UUID" 2>/dev/null || true
  fi
done

sleep 2

aws lambda create-event-source-mapping \
  --event-source-arn "$QUEUE_ARN" \
  --function-name order-fulfillment \
  --batch-size 10 > /dev/null 2>&1

echo "✓ Event source mapping created"

echo ""
echo "========================================="
echo "CREATING: API Gateway"
echo "========================================="

OLD_API_ID=$(aws apigatewayv2 get-apis --query "Items[?Name=='order-api'].ApiId" --output text 2>/dev/null || echo "None")
if [ ! -z "$OLD_API_ID" ] && [ "$OLD_API_ID" != "None" ]; then
  aws apigatewayv2 delete-api --api-id "$OLD_API_ID" 2>/dev/null || true
  sleep 2
fi

API_ID=$(aws apigatewayv2 create-api \
  --name order-api \
  --protocol-type HTTP \
  --query 'ApiId' \
  --output text)

echo "API ID: $API_ID"

PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)

INTEGRATION_ID=$(aws apigatewayv2 create-integration \
  --api-id "$API_ID" \
  --integration-type AWS_PROXY \
  --integration-method POST \
  --payload-format-version 2.0 \
  --target-arn "$PROCESSOR_ARN" \
  --query 'IntegrationId' \
  --output text)

aws apigatewayv2 create-route \
  --api-id "$API_ID" \
  --route-key "POST /order" \
  --target "integrations/$INTEGRATION_ID" > /dev/null 2>&1

aws apigatewayv2 create-stage \
  --api-id "$API_ID" \
  --stage-name dev \
  --auto-deploy > /dev/null 2>&1

echo "✓ API Gateway created"

echo ""
echo "========================================="
echo "VERIFICATION"
echo "========================================="

echo ""
echo "Lambda Functions:"
aws lambda list-functions --query 'Functions[].FunctionName' --output text

echo ""
echo "Event Source Mappings:"
aws lambda list-event-source-mappings --query 'EventSourceMappings[].FunctionName' --output text

echo ""
echo "API Gateway:"
aws apigatewayv2 get-apis --query 'Items[].ApiId' --output text

echo ""
echo "========================================="
echo "✓ DEPLOYMENT COMPLETE!"
echo "========================================="
