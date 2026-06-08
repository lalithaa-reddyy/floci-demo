# Monitoring & Debugging Guide

## Overview

This project now includes comprehensive monitoring and debugging tools for the Floci Order Pipeline. Everything is set up to automatically send email notifications when orders are fulfilled.

---

## 📁 New Files Created

### Monitoring Scripts
1. **`monitor-all.sh`** - Automated comprehensive report of all services
2. **`monitor-interactive.sh`** - Interactive menu for selective monitoring

### Documentation
3. **`COMMANDS_REFERENCE.md`** - Complete command reference for all AWS services
4. **`DEMO_MONITORING_GUIDE.md`** - Step-by-step demo walkthrough with troubleshooting

### Configuration Updates
5. **`init-scripts/01-setup.sh`** - Updated to add email subscription to SNS topic
6. **`deploy.sh`** - Updated to set TOPIC_ARN environment variables
7. **`test_pipeline.sh`** - Updated with SNS verification tests

---

## 🚀 Quick Start

### 1. One-Command Complete Setup
```bash
docker-compose up -d                # Start services
bash init-scripts/01-setup.sh        # Initialize AWS resources
bash deploy.sh                       # Deploy Lambda functions
bash test_pipeline.sh                # Run all tests
```

### 2. Monitor Everything
```bash
bash monitor-all.sh    # Full comprehensive report
```

### 3. Send Test Order
```bash
bash demo-test.sh      # Send test order through API
```

### 4. Check Your Email
Look for an email from AWS SNS confirming the subscription (first time only), then you'll receive order notifications.

---

## 📊 Monitoring Options

### Option 1: Automated Report (Easiest)
```bash
bash monitor-all.sh
```
**Shows:**
- ✓ DynamoDB order count and details
- ✓ S3 receipt files
- ✓ SQS queue status
- ✓ SNS subscriptions and configuration
- ✓ Kinesis events
- ✓ Lambda function status
- ✓ CloudWatch logs
- ✓ API Gateway configuration

**Best for:** Demo presentations, quick verification, final checks

---

### Option 2: Interactive Menu (Most Flexible)
```bash
bash monitor-interactive.sh
```
**Features:**
- 23 different monitoring options
- Menu-driven interface
- Color-coded output
- Real-time data
- Ability to clear data (if needed)

**Options include:**
- View orders count
- List all orders with details
- View specific order by ID
- Check receipts in S3
- Monitor queue status
- Send test messages
- View Lambda logs
- Test API endpoints
- And more...

**Best for:** Exploration, debugging, learning the system

---

### Option 3: Manual Commands (Most Control)
See `COMMANDS_REFERENCE.md` for individual commands organized by service.

**Best for:** Integration with other tools, scripting, specific checks

---

## 📧 Email Notifications (SNS Configuration)

### How It Works
1. When an order is fulfilled, the Lambda function publishes to SNS
2. SNS sends an email to your configured address
3. You receive notifications for every order processed

### Configuration
- **Email**: lreddy1@evoketechnologies.com
- **Topic**: order-events
- **Event Type**: ORDER_FULFILLED
- **Includes**: Order ID, Customer ID, Total Amount, Item Count, Timestamp

### First Time Setup
1. An email will be sent to your address asking to confirm the subscription
2. Click the confirmation link in the email
3. After that, you'll automatically receive notifications for each order

### Verify Subscription
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --output table
```

Look for status that shows the subscription ARN (not "PendingConfirmation")

---

## 🔍 What to Check After Sending an Order

### 1. Lambda Execution (CloudWatch Logs)
```bash
aws logs tail /aws/lambda/order-fulfillment --follow
```

### 2. DynamoDB (Order Storage)
```bash
aws dynamodb scan --table-name Orders --output table
```

### 3. S3 (Receipt Files)
```bash
aws s3 ls s3://order-receipts --recursive
```

### 4. SNS (Email Notification)
Check your email inbox for the notification

### 5. Kinesis (Event Stream)
```bash
SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text)
ITERATOR=$(aws kinesis get-shard-iterator --stream-name order-stream --shard-id "$SHARD_ID" --shard-iterator-type TRIM_HORIZON --query 'ShardIterator' --output text)
aws kinesis get-records --shard-iterator "$ITERATOR" --output json | python -m json.tool
```

---

## 🛠️ Common Commands

### Check Order Count
```bash
aws dynamodb scan --table-name Orders --select COUNT --query 'Count' --output text
```

### View Latest Order (Full Details)
```bash
aws dynamodb scan --table-name Orders --limit 1 --query 'Items[0]' --output json | python -m json.tool
```

### View Latest Receipt
```bash
LATEST=$(aws s3 ls s3://order-receipts --recursive --query 'sort_by(Contents, &LastModified)[-1].Key' --output text)
aws s3 cp s3://order-receipts/$LATEST - | python -m json.tool
```

### Check SQS Queue
```bash
aws sqs get-queue-attributes \
  --queue-url $(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text) \
  --attribute-names All \
  --output table
```

### Send Test SNS Message
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns publish --topic-arn "$TOPIC_ARN" --subject "Test" --message "This is a test"
```

### Follow Lambda Logs
```bash
aws logs tail /aws/lambda/order-fulfillment --follow
```

---

## 📋 Environment Variables Set Automatically

The `deploy.sh` script now automatically sets these for both Lambda functions:

```
TOPIC_ARN=arn:aws:sns:us-east-1:000000000000:order-events
TABLE_NAME=Orders
BUCKET_NAME=order-receipts
STREAM_NAME=order-stream
```

Verify they're set:
```bash
aws lambda get-function-configuration --function-name order-fulfillment --query 'Environment.Variables' --output table
```

---

## 🐛 Troubleshooting

### Orders Not Appearing in DynamoDB
1. Check Lambda logs: `aws logs tail /aws/lambda/order-fulfillment --follow`
2. Check SQS queue: See commands above
3. Verify environment variables are set

### Not Receiving Email Notifications
1. Check SNS subscription status (see "Email Notifications" section)
2. Confirm the subscription (link in your email)
3. Send a test message to verify
4. Check TOPIC_ARN is set in Lambda environment

### API Not Responding
1. Check container: `docker-compose ps`
2. Verify API Gateway exists: `aws apigatewayv2 get-apis --output table`
3. Check Lambda functions: `aws lambda list-functions --output table`

### Logs Not Appearing
1. Check log groups: `aws logs describe-log-groups --output table`
2. Wait a few seconds for logs to appear
3. Check function execution: `aws lambda invoke --function-name order-fulfillment /tmp/out.json && cat /tmp/out.json`

---

## 📊 Database & File Structure

### DynamoDB Table: `Orders`
```
{
  "orderId": "ORDER-123",
  "customerId": "CUST-001",
  "status": "FULFILLED",
  "totalAmount": 99.99,
  "itemCount": 1,
  "items": "[{...}]",
  "shippingAddress": "123 Main St",
  "fulfilledAt": "2024-01-15T10:30:00"
}
```

### S3 Receipts: `order-receipts/`
```
ORDER-123.json
ORDER-124.json
ORDER-125.json
```

### SNS Message Format
```json
{
  "eventType": "ORDER_FULFILLED",
  "orderId": "ORDER-123",
  "customerId": "CUST-001",
  "totalAmount": 99.99,
  "itemCount": 1,
  "timestamp": "2024-01-15T10:30:00"
}
```

---

## 🎯 Use Cases

### Use Case 1: Quick Demo Verification
```bash
bash monitor-all.sh        # Verify everything is working
bash demo-test.sh          # Send test order
bash monitor-all.sh        # See results
```

### Use Case 2: Detailed Exploration
```bash
bash monitor-interactive.sh  # Choose what to explore
# Menu will let you:
# - Check specific services
# - View specific records
# - Send test messages
# - View logs
```

### Use Case 3: Production-like Testing
```bash
# Send multiple orders
for i in {1..10}; do
  bash demo-test.sh
  sleep 1
done

# Monitor results
bash monitor-all.sh
```

### Use Case 4: Debugging
```bash
aws logs tail /aws/lambda/order-fulfillment --follow  # Watch logs in real-time
bash demo-test.sh                                      # Send test order
# Watch what happens in the logs
```

---

## 📈 Performance Tips

### Real-time Monitoring
```bash
# Watch order count every 2 seconds
watch -n 2 'aws dynamodb scan --table-name Orders --select COUNT --query "Count" --output text'
```

### Stream Logs
```bash
aws logs tail /aws/lambda/order-fulfillment --follow
```

### Query Specific Orders
```bash
# Get all orders for a customer
aws dynamodb scan \
  --table-name Orders \
  --filter-expression "customerId = :id" \
  --expression-attribute-values '{":id":{"S":"CUST-001"}}' \
  --output table
```

---

## 🔗 Related Documentation

- `COMMANDS_REFERENCE.md` - Complete command reference
- `DEMO_MONITORING_GUIDE.md` - Detailed demo walkthrough
- `README.md` - Project overview
- `PROJECT_STRUCTURE.md` - Architecture details

---

## 📞 Support

If you encounter issues:
1. Check the troubleshooting section above
2. Review CloudWatch logs: `aws logs tail /aws/lambda/order-fulfillment --follow`
3. Use the interactive monitor: `bash monitor-interactive.sh`
4. Check the COMMANDS_REFERENCE.md for specific service commands

---

## ✅ Verification Checklist

After setup, verify:
- [ ] Docker container is running: `docker-compose ps`
- [ ] All AWS resources created: `bash monitor-all.sh`
- [ ] Email subscription confirmed (check your email)
- [ ] Test order sent successfully: `bash demo-test.sh`
- [ ] Order appears in DynamoDB
- [ ] Receipt appears in S3
- [ ] Email notification received
- [ ] Logs show successful execution

---

## 📝 Notes

- All services use the same Floci endpoint: `http://localhost:4566`
- AWS credentials are mocked for local testing
- No real AWS resources are used (everything runs locally)
- Data persists in `./floci-data/` directory
- Email notifications only work if TOPIC_ARN is configured in Lambda

Enjoy monitoring! 🎉
