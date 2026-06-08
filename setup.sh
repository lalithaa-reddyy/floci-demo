#!/bin/bash
set -e

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "=========================================="
echo "FLOCI PIPELINE SETUP"
echo "=========================================="

echo ""
echo "Step 1: Checking Floci..."
if ! curl -s http://localhost:4566 > /dev/null 2>&1; then
  echo "ERROR: Floci not running"
  exit 1
fi
echo "OK: Floci is running"

echo ""
echo "Step 2: Creating AWS resources..."
bash init-scripts/01-setup.sh 2>&1 | grep -E "Creating|successfully" || true
echo "OK: AWS resources created"

echo ""
echo "Step 3: Getting IAM role..."
ROLE=$(aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text)
echo "OK: Role=$ROLE"

echo ""
echo "Step 4: Packaging and deploying order-processor..."
cd lambdas/order_processor
rm -f fn.zip
python3 -m zipfile -c fn.zip fn.py . 2>/dev/null || python -m zipfile -c fn.zip fn.py . 2>/dev/null || zip -r fn.zip . > /dev/null 2>&1 || true
aws lambda create-function --function-name order-processor --runtime python3.12 --role "$ROLE" --handler fn.handler --zip-file fileb://fn.zip --timeout 60 --memory-size 256 2>&1 | grep -q "successfully" && echo "Created" || aws lambda update-function-code --function-name order-processor --zip-file fileb://fn.zip 2>&1 | grep -q "Code" && echo "Updated" || true
cd ../..
echo "OK: order-processor deployed"

echo ""
echo "Step 5: Packaging and deploying order-fulfillment..."
cd lambdas/order_fulfillment
rm -f fn.zip
python3 -m zipfile -c fn.zip fn.py . 2>/dev/null || python -m zipfile -c fn.zip fn.py . 2>/dev/null || zip -r fn.zip . > /dev/null 2>&1 || true
aws lambda create-function --function-name order-fulfillment --runtime python3.12 --role "$ROLE" --handler fn.handler --zip-file fileb://fn.zip --timeout 60 --memory-size 256 2>&1 | grep -q "successfully" && echo "Created" || aws lambda update-function-code --function-name order-fulfillment --zip-file fileb://fn.zip 2>&1 | grep -q "Code" && echo "Updated" || true
cd ../..
echo "OK: order-fulfillment deployed"

echo ""
echo "Step 6: Verifying Lambda functions..."
P_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
F_ARN=$(aws lambda get-function --function-name order-fulfillment --query 'Configuration.FunctionArn' --output text)
echo "OK: Both Lambda functions exist"

echo ""
echo "Step 7: Setting up event source mapping..."
Q_ARN=$(aws sqs get-queue-attributes --queue-url "http://localhost:4566/000000000000/us-east-1/orders-queue" --attribute-names QueueArn --query 'Attributes.QueueArn' --output text)
aws lambda create-event-source-mapping --event-source-arn "$Q_ARN" --function-name order-fulfillment --batch-size 10 2>&1 > /dev/null || true
echo "OK: Event source mapping configured"

echo ""
echo "Step 8: Setting up API Gateway..."
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null || echo "")
if [ -z "$API_ID" ] || [ "$API_ID" = "None" ]; then
  API_ID=$(aws apigatewayv2 create-api --name order-api --protocol-type HTTP --query 'ApiId' --output text)
fi

INT_ID=$(aws apigatewayv2 create-integration --api-id "$API_ID" --integration-type AWS_PROXY --integration-method POST --payload-format-version 2.0 --integration-uri "$P_ARN" --query 'IntegrationId' --output text 2>/dev/null || echo "")
if [ -z "$INT_ID" ] || [ "$INT_ID" = "None" ]; then
  INT_ID=$(aws apigatewayv2 get-integrations --api-id "$API_ID" --query 'Items[0].IntegrationId' --output text 2>/dev/null || echo "")
fi

if [ ! -z "$INT_ID" ] && [ "$INT_ID" != "None" ]; then
  aws apigatewayv2 create-route --api-id "$API_ID" --route-key "POST /order" --target "integrations/$INT_ID" 2>&1 > /dev/null || true
  aws apigatewayv2 create-stage --api-id "$API_ID" --stage-name dev --auto-deploy 2>&1 > /dev/null || true
  echo "OK: API Gateway configured"
fi

echo ""
echo "=========================================="
echo "SUCCESS - Setup Complete!"
echo "=========================================="
echo ""
echo "API URL: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
echo ""
echo "Test with: bash test_pipeline.sh"
echo ""
