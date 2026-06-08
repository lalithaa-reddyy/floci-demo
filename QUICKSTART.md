# Quick Start Guide - Floci Order Pipeline

Get everything running in 5 minutes.

## Prerequisites Check

```bash
# Verify all tools installed
docker --version      # or podman --version
aws --version
python --version
curl --version
```

## 1. Start Floci (1 minute)

```bash
cd C:\Users\lreddy1\floci-order-pipeline

# Start the container
docker-compose up -d

# Verify it's running
curl http://localhost:4566

# Check logs
docker-compose logs floci
```

**Expected**: HTTP 200 response + Floci welcome message

## 2. Setup AWS Resources (1 minute)

```bash
# Configure AWS credentials (dummy)
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

# Run setup script (creates all resources)
bash init-scripts/01-setup.sh

# This creates:
# ✓ S3 bucket: order-receipts
# ✓ SQS queue: orders-queue
# ✓ DynamoDB table: Orders
# ✓ SNS topic: order-events
# ✓ Kinesis stream: order-stream
# ✓ IAM role for Lambda
```

## 3. Deploy Lambda Functions (2 minutes)

```bash
bash deploy.sh

# This:
# ✓ Packages both Lambda functions
# ✓ Uploads to Floci
# ✓ Creates API Gateway route
# ✓ Configures SQS → Lambda trigger
```

## 4. Test Everything (1 minute)

```bash
bash test_pipeline.sh

# This:
# ✓ Checks all services are working
# ✓ Sends a sample order
# ✓ Verifies data in all systems
# ✓ Generates a comprehensive report
```

## Send Your First Order

```bash
# Get API ID
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)

# Send order
curl -X POST \
  http://localhost:4566/restapis/$API_ID/dev/_user_request_/order \
  -H "Content-Type: application/json" \
  -d '{
    "customerId": "CUST-001",
    "items": [
      {"sku": "ITEM-A", "quantity": 2, "price": 49.99},
      {"sku": "ITEM-B", "quantity": 1, "price": 19.99}
    ],
    "shippingAddress": "123 Main St, Hyderabad, India"
  }'

# Expected: {"orderId": "...", "status": "received"}
```

## Inspect Results

### DynamoDB (Orders stored here)
```bash
aws dynamodb scan --table-name Orders
```

### S3 (Receipts stored here)
```bash
aws s3 ls s3://order-receipts/ --recursive
aws s3 cp s3://order-receipts/{orderId}.json - | jq .
```

### Kinesis (Audit trail)
```bash
SHARD=$(aws kinesis describe-stream --stream-name order-stream \
  --query 'StreamDescription.Shards[0].ShardId' --output text)

ITERATOR=$(aws kinesis get-shard-iterator \
  --stream-name order-stream \
  --shard-id $SHARD \
  --shard-iterator-type TRIM_HORIZON \
  --query 'ShardIterator' --output text)

aws kinesis get-records --shard-iterator $ITERATOR
```

### Lambda Logs
```bash
# View logs in real-time
aws logs tail /aws/lambda --follow

# Or specific function
aws logs tail /aws/lambda/order-processor --follow
```

## Common Tasks

### Stop Everything
```bash
docker-compose down
```

### Remove All Data (Fresh Start)
```bash
docker-compose down -v
docker-compose up -d
bash init-scripts/01-setup.sh
bash deploy.sh
```

### Debug Lambda Errors
```bash
# Check function status
aws lambda get-function --function-name order-processor

# View logs
aws logs tail /aws/lambda/order-fulfillment --follow

# Invoke manually
aws lambda invoke \
  --function-name order-processor \
  --payload '{"body": "{}"}' \
  output.json
```

### Check SQS Queue
```bash
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)

# Count messages
aws sqs get-queue-attributes \
  --queue-url $QUEUE_URL \
  --attribute-names ApproximateNumberOfMessages

# Receive messages (doesn't delete)
aws sqs receive-message \
  --queue-url $QUEUE_URL \
  --max-number-of-messages 10
```

## Troubleshooting

**Container won't start?**
```bash
docker logs floci
docker stats  # Check memory/CPU
```

**AWS commands not working?**
```bash
# Set credentials
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566
```

**Lambda not processing messages?**
```bash
# Check event source mapping
aws lambda list-event-source-mappings

# View logs
aws logs tail /aws/lambda/order-fulfillment --follow
```

## Architecture Quick Reference

```
HTTP POST /order
       ↓
  API Gateway (HTTP API v2)
       ↓
Lambda: order-processor
  - Parse & validate
  - Generate orderId
  - Send to SQS & Kinesis
       ↓
    SQS Queue
       ↓
Lambda: order-fulfillment (triggered automatically)
  - Store in DynamoDB
  - Upload receipt to S3
  - Publish to SNS
  - Put event in Kinesis
```

## Next Steps

1. **Read README.md** for detailed architecture explanation
2. **Modify Lambda functions** to add your business logic
3. **Add SNS subscribers** (email, SMS, HTTP endpoints)
4. **Scale to production** on real AWS

## Quick Commands Cheatsheet

```bash
# Container
docker-compose up -d       # Start
docker-compose down        # Stop
docker logs floci -f       # View logs

# Setup
bash init-scripts/01-setup.sh    # Create AWS resources
bash deploy.sh             # Deploy Lambda functions
bash test_pipeline.sh      # Run tests

# AWS Resources
aws sqs list-queues                  # List queues
aws dynamodb list-tables             # List tables
aws s3 ls                            # List buckets
aws kinesis list-streams             # List streams
aws lambda list-functions            # List Lambdas
aws logs describe-log-groups         # List log groups

# Testing
curl http://localhost:4566           # Health check
bash test_pipeline.sh               # Full test suite
```

---

For detailed documentation, see **README.md**

**Status**: ✅ Ready to use
**Version**: 1.0
**Date**: 2026-05-29
