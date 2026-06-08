# Demo Monitoring Guide

This guide explains how to monitor and test the Floci Order Pipeline demo.

---

## Quick Start

### 1. Setup Environment
```bash
# Start Docker container
docker-compose up -d

# Run initialization
bash init-scripts/01-setup.sh

# Deploy Lambdas
bash deploy.sh

# Run tests
bash test_pipeline.sh
```

### 2. Choose Your Monitoring Method

#### Option A: Full Automated Summary (Easiest)
```bash
bash monitor-all.sh
```
This runs all checks and displays everything in one comprehensive report.

#### Option B: Interactive Menu (Recommended for Exploration)
```bash
bash monitor-interactive.sh
```
Provides a menu-driven interface to explore each service individually.

#### Option C: Manual Commands (For Specific Checks)
Use commands from `COMMANDS_REFERENCE.md` to run specific checks.

---

## What to Monitor

### After Sending a Test Order

When you send a test order through the API, here's what happens and where to check:

```
1. API Gateway receives request
   → Check: curl or monitor API endpoint

2. order-processor Lambda executes
   → Check: Lambda logs in CloudWatch

3. Message sent to SQS Queue
   → Check: SQS queue status

4. order-fulfillment Lambda processes message
   → Check: Lambda logs and environment variables

5. Order stored in DynamoDB
   → Check: DynamoDB Orders table

6. Receipt saved to S3
   → Check: S3 bucket contents

7. Notification published to SNS
   → Check: SNS topic and email subscription
   → Check: Your email inbox

8. Event recorded in Kinesis
   → Check: Kinesis stream events
```

---

## Commands Cheatsheet

### Send a Test Order
```bash
bash demo-test.sh
```
or manually:
```bash
curl -X POST http://localhost:4566/restapis/[API_ID]/dev/_user_request_/order \
  -H "Content-Type: application/json" \
  -d '{"customerId":"CUST-001","items":[{"sku":"ITEM-A","quantity":1,"price":99.99}],"shippingAddress":"123 Main St"}'
```

### Check Orders in DynamoDB
```bash
aws dynamodb scan --table-name Orders --output table
```

### View Receipts in S3
```bash
aws s3 ls s3://order-receipts --recursive
```

### Check SQS Queue
```bash
aws sqs get-queue-attributes \
  --queue-url $(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text) \
  --attribute-names All \
  --output table
```

### View SNS Subscriptions
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --output table
```

### View Lambda Logs
```bash
aws logs tail /aws/lambda/order-fulfillment --follow
```

### Check Kinesis Events
```bash
SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text)
ITERATOR=$(aws kinesis get-shard-iterator --stream-name order-stream --shard-id "$SHARD_ID" --shard-iterator-type TRIM_HORIZON --query 'ShardIterator' --output text)
aws kinesis get-records --shard-iterator "$ITERATOR" --output json | python -m json.tool
```

---

## Monitoring Tools Overview

### 1. **monitor-all.sh** (Automated Report)
- **When to use**: You want a complete overview of the entire system
- **Output**: Comprehensive table showing all services and their status
- **Time**: ~5-10 seconds
- **Best for**: Demo presentations, final verification

### 2. **monitor-interactive.sh** (Interactive Menu)
- **When to use**: You want to explore specific services
- **Features**: Menu-driven interface with 23 different checks
- **Best for**: Debugging, learning, troubleshooting
- **Example**: "Show me just the DynamoDB orders" or "What's in S3?"

### 3. **COMMANDS_REFERENCE.md** (Manual Commands)
- **When to use**: You need a specific command or want to understand the APIs
- **Format**: Copy-paste ready commands organized by service
- **Best for**: Integration with other tools, scripting, deep dives

---

## Step-by-Step Demo Walkthrough

### Step 1: Verify All Services Are Running
```bash
bash monitor-all.sh
```
**Look for**: ✓ symbols next to each service

### Step 2: Send a Test Order
```bash
curl -X POST http://localhost:4566/restapis/$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)/dev/_user_request_/order \
  -H "Content-Type: application/json" \
  -d '{"customerId":"DEMO-001","items":[{"sku":"DEMO-ITEM","quantity":1,"price":99.99}],"shippingAddress":"Demo Address"}'
```

### Step 3: Check DynamoDB (Should see new order)
```bash
aws dynamodb scan --table-name Orders --output table
```

### Step 4: Check S3 (Should see receipt)
```bash
aws s3 ls s3://order-receipts --recursive
```

### Step 5: View the Receipt
```bash
aws s3 cp s3://order-receipts/DEMO-001.json - | python -m json.tool
```

### Step 6: Check Email (SNS Notification)
- Go to your email inbox
- Look for an email from AWS SNS
- You should see the order fulfillment notification

### Step 7: Check Kinesis (Should see event)
```bash
SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text)
ITERATOR=$(aws kinesis get-shard-iterator --stream-name order-stream --shard-id "$SHARD_ID" --shard-iterator-type TRIM_HORIZON --query 'ShardIterator' --output text)
aws kinesis get-records --shard-iterator "$ITERATOR" --output json | python -m json.tool
```

### Step 8: Check CloudWatch Logs
```bash
aws logs tail /aws/lambda/order-fulfillment --follow
```

---

## Common Issues & How to Debug

### Order Not Appearing in DynamoDB
1. Check Lambda logs:
   ```bash
   aws logs tail /aws/lambda/order-fulfillment --follow
   ```
2. Check SQS queue:
   ```bash
   aws sqs get-queue-attributes --queue-url $(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text) --attribute-names All --output table
   ```
3. Verify TOPIC_ARN environment variable is set:
   ```bash
   aws lambda get-function-configuration --function-name order-fulfillment --query 'Environment.Variables' --output table
   ```

### Email Not Received
1. Check SNS subscription:
   ```bash
   TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
   aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --output table
   ```
2. Check subscription status - it should say "arn:aws:sns..." not "PendingConfirmation"
3. Look in your email for AWS SNS confirmation email and click the link
4. Send a test message:
   ```bash
   TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
   aws sns publish --topic-arn "$TOPIC_ARN" --subject "Test" --message "Test message"
   ```

### S3 Receipt Not Appearing
1. Check Lambda logs for S3 errors
2. Verify S3 bucket exists:
   ```bash
   aws s3 ls
   ```
3. Check bucket contents:
   ```bash
   aws s3 ls s3://order-receipts --recursive
   ```

### API Not Responding
1. Check if container is running:
   ```bash
   docker-compose ps
   ```
2. Verify API Gateway was created:
   ```bash
   aws apigatewayv2 get-apis --output table
   ```
3. Check Lambda function exists:
   ```bash
   aws lambda list-functions --output table
   ```

---

## Performance Tips

### For Faster Monitoring
1. Use specific commands instead of full report:
   ```bash
   aws dynamodb scan --table-name Orders --select COUNT --query 'Count' --output text
   ```

2. Keep a log tail running:
   ```bash
   aws logs tail /aws/lambda/order-fulfillment --follow
   ```

3. Use watch for real-time updates:
   ```bash
   watch -n 2 'aws dynamodb scan --table-name Orders --select COUNT --query "Count" --output text'
   ```

### For Large Data Sets
1. Limit query results:
   ```bash
   aws dynamodb scan --table-name Orders --limit 10 --output table
   ```

2. Use filters:
   ```bash
   aws dynamodb scan --table-name Orders --filter-expression "attribute_exists(fulfillmentId)" --output table
   ```

---

## Useful Aliases

Add these to your `.bashrc` or `.bash_profile`:

```bash
# Quick monitoring
alias monitor='bash monitor-all.sh'
alias monitor-ui='bash monitor-interactive.sh'

# DynamoDB
alias orders='aws dynamodb scan --table-name Orders --output table'
alias orders-count='aws dynamodb scan --table-name Orders --select COUNT --query Count --output text'

# S3
alias receipts='aws s3 ls s3://order-receipts --recursive'

# SQS
alias queue-status='aws sqs get-queue-attributes --queue-url $(aws sqs get-queue-url --queue-name orders-queue --query QueueUrl --output text) --attribute-names All --output table'

# Lambda Logs
alias logs-processor='aws logs tail /aws/lambda/order-processor --follow'
alias logs-fulfillment='aws logs tail /aws/lambda/order-fulfillment --follow'

# API Test
alias send-order='bash demo-test.sh'
```

Then use:
```bash
monitor        # Run full report
orders         # List all orders
queue-status   # Check SQS queue
logs-fulfillment  # Follow Lambda logs
```

---

## Summary

| Task | Command | Time |
|------|---------|------|
| Full Report | `bash monitor-all.sh` | 5-10s |
| Interactive | `bash monitor-interactive.sh` | Manual |
| Count Orders | `aws dynamodb scan --table-name Orders --select COUNT --query Count --output text` | 1s |
| List Receipts | `aws s3 ls s3://order-receipts --recursive` | 1s |
| Check Queue | `aws sqs get-queue-attributes --queue-url ... --attribute-names All --output table` | 1s |
| View Logs | `aws logs tail /aws/lambda/order-fulfillment --follow` | Real-time |
| Test Order | `bash demo-test.sh` | 2-3s |

---

## Next Steps

1. **Send a test order** using `bash demo-test.sh`
2. **Monitor everything** using `bash monitor-all.sh`
3. **Check your email** for SNS notification
4. **View results** in DynamoDB, S3, and Kinesis
5. **Troubleshoot** using CloudWatch logs if needed

For detailed commands, see `COMMANDS_REFERENCE.md`
