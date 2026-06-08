#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "=========================================="
echo "FLOCI PIPELINE - COMPLETE SETUP"
echo "=========================================="

# Step 1: Verify Floci is running
echo ""
echo "Step 1: Checking Floci..."
if ! curl -s http://localhost:4566 > /dev/null 2>&1; then
  echo "ERROR: Floci not running"
  exit 1
fi
echo "✓ Floci is running"

# Step 2: Create all AWS resources
echo ""
echo "Step 2: Creating AWS resources..."
bash init-scripts/01-setup.sh 2>&1 | grep -E "(Creating|successfully)" || true
echo "✓ AWS resources created"

# Step 3: Get IAM role
echo ""
echo "Step 3: Getting IAM role..."
ROLE_ARN=$(aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text 2>/dev/null)
if [ -z "$ROLE_ARN" ]; then
  echo "ERROR: Could not get IAM role"
  exit 1
fi
echo "✓ Role obtained"

# Step 4: Deploy order-processor Lambda
echo ""
echo "Step 4: Deploying order-processor..."
cd lambdas/order_processor

# Create zip with existing dependencies using Python
echo "Creating deployment package..."
rm -f fn.zip 2>/dev/null || true

python << 'ZIPSCRIPT'
import zipfile
import os
import glob

def zipdir(path, ziph):
    for root, dirs, files in os.walk(path):
        # Skip cache and unnecessary files
        dirs[:] = [d for d in dirs if d not in ['__pycache__', '.git', '.pytest_cache']]
        for file in files:
            if not file.endswith(('.pyc', '.pyo')):
                file_path = os.path.join(root, file)
                arcname = os.path.relpath(file_path, '.')
                ziph.write(file_path, arcname)

with zipfile.ZipFile('fn.zip', 'w', zipfile.ZIP_DEFLATED) as zipf:
    # Add fn.py
    if os.path.exists('fn.py'):
        zipf.write('fn.py', 'fn.py')
    # Add all dependencies
    for item in os.listdir('.'):
        if os.path.isdir(item) and item not in ['__pycache__', '.git', '.pytest_cache']:
            zipdir(item, zipf)

print("Zip created successfully")
ZIPSCRIPT

if [ ! -f fn.zip ] || [ ! -s fn.zip ]; then
  echo "ERROR: Could not create fn.zip"
  exit 1
fi

echo "Uploading to Lambda..."
aws lambda create-function \
  --function-name order-processor \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 \
  --output text > /dev/null 2>&1 || \
aws lambda update-function-code \
  --function-name order-processor \
  --zip-file fileb://fn.zip \
  --output text > /dev/null 2>&1

sleep 2
cd ../..
echo "✓ order-processor deployed"

# Step 5: Deploy order-fulfillment Lambda
echo ""
echo "Step 5: Deploying order-fulfillment..."
cd lambdas/order_fulfillment

# Create zip with existing dependencies using Python
echo "Creating deployment package..."
rm -f fn.zip 2>/dev/null || true

python << 'ZIPSCRIPT'
import zipfile
import os
import glob

def zipdir(path, ziph):
    for root, dirs, files in os.walk(path):
        # Skip cache and unnecessary files
        dirs[:] = [d for d in dirs if d not in ['__pycache__', '.git', '.pytest_cache']]
        for file in files:
            if not file.endswith(('.pyc', '.pyo')):
                file_path = os.path.join(root, file)
                arcname = os.path.relpath(file_path, '.')
                ziph.write(file_path, arcname)

with zipfile.ZipFile('fn.zip', 'w', zipfile.ZIP_DEFLATED) as zipf:
    # Add fn.py
    if os.path.exists('fn.py'):
        zipf.write('fn.py', 'fn.py')
    # Add all dependencies
    for item in os.listdir('.'):
        if os.path.isdir(item) and item not in ['__pycache__', '.git', '.pytest_cache']:
            zipdir(item, zipf)

print("Zip created successfully")
ZIPSCRIPT

if [ ! -f fn.zip ] || [ ! -s fn.zip ]; then
  echo "ERROR: Could not create fn.zip"
  exit 1
fi

echo "Uploading to Lambda..."
aws lambda create-function \
  --function-name order-fulfillment \
  --runtime python3.12 \
  --role "$ROLE_ARN" \
  --handler fn.handler \
  --zip-file fileb://fn.zip \
  --timeout 60 \
  --memory-size 256 \
  --output text > /dev/null 2>&1 || \
aws lambda update-function-code \
  --function-name order-fulfillment \
  --zip-file fileb://fn.zip \
  --output text > /dev/null 2>&1

sleep 2
cd ../..
echo "✓ order-fulfillment deployed"

# Step 6: Verify Lambda functions
echo ""
echo "Step 6: Verifying Lambda functions..."
PROCESSOR_ARN=$(aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text)
FULFILLMENT_ARN=$(aws lambda get-function --function-name order-fulfillment --query 'Configuration.FunctionArn' --output text)

if [ -z "$PROCESSOR_ARN" ] || [ -z "$FULFILLMENT_ARN" ]; then
  echo "ERROR: Lambda verification failed"
  aws lambda list-functions --query 'Functions[*].FunctionName' --output table
  exit 1
fi
echo "✓ Both Lambda functions verified"

# Step 7: Setup Event Source Mapping
echo ""
echo "Step 7: Setting up event source mapping..."
QUEUE_ARN=$(aws sqs get-queue-attributes \
  --queue-url "http://localhost:4566/000000000000/us-east-1/orders-queue" \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' \
  --output text 2>/dev/null)

aws lambda create-event-source-mapping \
  --event-source-arn "$QUEUE_ARN" \
  --function-name order-fulfillment \
  --batch-size 10 \
  2>/dev/null || true
echo "✓ Event source mapping configured"

# Step 8: Setup API Gateway
echo ""
echo "Step 8: Setting up API Gateway..."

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

if [ -z "$INTEGRATION_ID" ] || [ "$INTEGRATION_ID" = "None" ]; then
  INTEGRATION_ID=$(aws apigatewayv2 get-integrations \
    --api-id "$API_ID" \
    --query 'Items[0].IntegrationId' \
    --output text 2>/dev/null || echo "")
fi

if [ ! -z "$INTEGRATION_ID" ] && [ "$INTEGRATION_ID" != "None" ]; then
  aws apigatewayv2 create-route \
    --api-id "$API_ID" \
    --route-key "POST /order" \
    --target "integrations/$INTEGRATION_ID" \
    2>/dev/null || true

  aws apigatewayv2 create-stage \
    --api-id "$API_ID" \
    --stage-name dev \
    --auto-deploy \
    2>/dev/null || true

  echo "✓ API Gateway configured"
fi

# Final Summary
echo ""
echo "=========================================="
echo "✓ SETUP COMPLETE"
echo "=========================================="
echo ""
echo "API: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
echo ""
echo "Test: bash test_pipeline.sh"
echo ""
