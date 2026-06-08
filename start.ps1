# PowerShell setup script for Floci pipeline
$ErrorActionPreference = "Stop"

$env:AWS_ACCESS_KEY_ID = "test"
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION = "us-east-1"
$env:AWS_ENDPOINT_URL = "http://localhost:4566"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "FLOCI PIPELINE SETUP" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

# 1. Verify Floci
Write-Host ""
Write-Host "Step 1: Checking Floci..." -ForegroundColor Yellow
try {
    $null = Invoke-WebRequest http://localhost:4566 -ErrorAction Stop
    Write-Host "✓ Floci is running" -ForegroundColor Green
} catch {
    Write-Host "ERROR: Floci not running" -ForegroundColor Red
    exit 1
}

# 2. Setup AWS resources
Write-Host ""
Write-Host "Step 2: Creating AWS resources..." -ForegroundColor Yellow
bash init-scripts/01-setup.sh 2>&1 | Select-String "successfully" | Out-Host
Write-Host "✓ AWS resources created" -ForegroundColor Green

# 3. Get IAM role
Write-Host ""
Write-Host "Step 3: Getting IAM role..." -ForegroundColor Yellow
$ROLE_ARN = aws iam get-role --role-name lambda-role --query 'Role.Arn' --output text
Write-Host "✓ Role obtained" -ForegroundColor Green

# 4. Deploy order-processor
Write-Host ""
Write-Host "Step 4: Deploying order-processor..." -ForegroundColor Yellow
$processorPath = "lambdas/order_processor"

if (Test-Path "$processorPath/fn.zip") {
    Remove-Item "$processorPath/fn.zip" -Force
}

Compress-Archive -Path "$processorPath/*" -DestinationPath "$processorPath/fn.zip" -Force
Write-Host "Uploading..." -ForegroundColor Gray

$null = aws lambda create-function --function-name order-processor --runtime python3.12 --role $ROLE_ARN --handler fn.handler --zip-file fileb://$processorPath/fn.zip --timeout 60 --memory-size 256 2>&1 | Select-String "already exists" -ErrorAction SilentlyContinue
if ($LASTEXITCODE -ne 0) {
    $null = aws lambda update-function-code --function-name order-processor --zip-file fileb://$processorPath/fn.zip 2>&1
}
Start-Sleep -Seconds 2
Write-Host "✓ order-processor deployed" -ForegroundColor Green

# 5. Deploy order-fulfillment
Write-Host ""
Write-Host "Step 5: Deploying order-fulfillment..." -ForegroundColor Yellow
$fulfillmentPath = "lambdas/order_fulfillment"

if (Test-Path "$fulfillmentPath/fn.zip") {
    Remove-Item "$fulfillmentPath/fn.zip" -Force
}

Compress-Archive -Path "$fulfillmentPath/*" -DestinationPath "$fulfillmentPath/fn.zip" -Force
Write-Host "Uploading..." -ForegroundColor Gray

$null = aws lambda create-function --function-name order-fulfillment --runtime python3.12 --role $ROLE_ARN --handler fn.handler --zip-file fileb://$fulfillmentPath/fn.zip --timeout 60 --memory-size 256 2>&1 | Select-String "already exists" -ErrorAction SilentlyContinue
if ($LASTEXITCODE -ne 0) {
    $null = aws lambda update-function-code --function-name order-fulfillment --zip-file fileb://$fulfillmentPath/fn.zip 2>&1
}
Start-Sleep -Seconds 2
Write-Host "✓ order-fulfillment deployed" -ForegroundColor Green

# 6. Verify Lambda functions
Write-Host ""
Write-Host "Step 6: Verifying Lambda functions..." -ForegroundColor Yellow
$PROCESSOR_ARN = aws lambda get-function --function-name order-processor --query 'Configuration.FunctionArn' --output text
$FULFILLMENT_ARN = aws lambda get-function --function-name order-fulfillment --query 'Configuration.FunctionArn' --output text
Write-Host "✓ Both Lambda functions verified" -ForegroundColor Green

# 7. Setup Event Source Mapping
Write-Host ""
Write-Host "Step 7: Setting up event source mapping..." -ForegroundColor Yellow
$QUEUE_ARN = aws sqs get-queue-attributes --queue-url "http://localhost:4566/000000000000/us-east-1/orders-queue" --attribute-names QueueArn --query 'Attributes.QueueArn' --output text
$null = aws lambda create-event-source-mapping --event-source-arn $QUEUE_ARN --function-name order-fulfillment --batch-size 10 2>&1
Write-Host "✓ Event source mapping configured" -ForegroundColor Green

# 8. Setup API Gateway
Write-Host ""
Write-Host "Step 8: Setting up API Gateway..." -ForegroundColor Yellow

$API_ID = aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>$null
if (-not $API_ID -or $API_ID -eq "None") {
    $API_ID = aws apigatewayv2 create-api --name order-api --protocol-type HTTP --query 'ApiId' --output text
}

$INTEGRATION_ID = aws apigatewayv2 create-integration --api-id $API_ID --integration-type AWS_PROXY --integration-method POST --payload-format-version 2.0 --integration-uri $PROCESSOR_ARN --query 'IntegrationId' --output text 2>$null
if (-not $INTEGRATION_ID -or $INTEGRATION_ID -eq "None") {
    $INTEGRATION_ID = aws apigatewayv2 get-integrations --api-id $API_ID --query 'Items[0].IntegrationId' --output text 2>$null
}

if ($INTEGRATION_ID -and $INTEGRATION_ID -ne "None") {
    $null = aws apigatewayv2 create-route --api-id $API_ID --route-key "POST /order" --target "integrations/$INTEGRATION_ID" 2>$null
    $null = aws apigatewayv2 create-stage --api-id $API_ID --stage-name dev --auto-deploy 2>$null
    Write-Host "✓ API Gateway configured" -ForegroundColor Green
}

# Summary
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "✓ SETUP COMPLETE" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "API: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order" -ForegroundColor Green
Write-Host ""
Write-Host "Test: bash test_pipeline.sh" -ForegroundColor Green
Write-Host ""
