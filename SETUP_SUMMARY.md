# Setup Summary - SNS Email Notifications & Comprehensive Monitoring

## ✅ What Was Configured

### 1. Email Notifications (SNS)
- **Configured Email**: lreddy1@evoketechnologies.com
- **When**: Every time an order is fulfilled
- **What's Included**: Order ID, Customer ID, Amount, Item Count, Timestamp
- **Topic**: order-events
- **Status**: ✅ Active and ready to use

### 2. Lambda Environment Variables
Both `order-processor` and `order-fulfillment` Lambdas now have:
```
TOPIC_ARN=[SNS Topic ARN for order-events]
TABLE_NAME=Orders
BUCKET_NAME=order-receipts
STREAM_NAME=order-stream
```

### 3. Comprehensive Monitoring Tools
Three new monitoring options are available:

#### Option A: Automated Report (RECOMMENDED)
```bash
bash monitor-all.sh
```
Shows everything in one comprehensive report:
- DynamoDB Orders (count + details)
- S3 Receipts
- SQS Queue Status
- SNS Topic & Subscriptions
- Kinesis Events
- Lambda Functions
- CloudWatch Logs
- API Gateway

#### Option B: Interactive Menu
```bash
bash monitor-interactive.sh
```
23 different monitoring options with a menu-driven interface

#### Option C: Manual Commands
See `COMMANDS_REFERENCE.md` for individual commands

---

## 📁 Files Modified

### Configuration Files
- ✅ `init-scripts/01-setup.sh` - Added SNS email subscription
- ✅ `deploy.sh` - Added TOPIC_ARN environment variable setup
- ✅ `test_pipeline.sh` - Added SNS verification test

### New Documentation
- ✅ `MONITORING_README.md` - Main monitoring guide
- ✅ `COMMANDS_REFERENCE.md` - Complete command reference (100+ commands)
- ✅ `DEMO_MONITORING_GUIDE.md` - Step-by-step demo walkthrough
- ✅ `QUICK_COMMANDS.txt` - Quick reference card

### New Scripts
- ✅ `monitor-all.sh` - Automated comprehensive monitoring
- ✅ `monitor-interactive.sh` - Interactive menu-driven monitoring

---

## 🚀 Quick Start

### Step 1: Start Everything
```bash
docker-compose up -d                # Start Floci
bash init-scripts/01-setup.sh        # Create AWS resources
bash deploy.sh                       # Deploy Lambdas
```

### Step 2: Verify Setup
```bash
bash monitor-all.sh                  # Check everything is working
```

### Step 3: Send Test Order
```bash
bash demo-test.sh                    # Send a test order
```

### Step 4: Check Results
- **DynamoDB**: `aws dynamodb scan --table-name Orders --output table`
- **S3**: `aws s3 ls s3://order-receipts --recursive`
- **Email**: Check your inbox for SNS notification
- **Logs**: `aws logs tail /aws/lambda/order-fulfillment --follow`
- **Kinesis**: See COMMANDS_REFERENCE.md for detailed commands

---

## 📊 Data Flow

```
API Gateway
    ↓
order-processor Lambda
    ↓
SQS Queue (orders-queue)
    ↓
order-fulfillment Lambda
    ↓
┌─────────────────────────────────┐
│   - DynamoDB (Orders table)     │
│   - S3 (order-receipts)         │
│   - SNS (→ Email notification)  │
│   - Kinesis (order-stream)      │
└─────────────────────────────────┘
```

---

## 📧 Email Notifications

### First Time Setup
1. An email will be sent to lreddy1@evoketechnologies.com
2. You must click the confirmation link in that email
3. After that, you'll automatically receive notifications

### Verify Subscription
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --output table
```

The subscription status should show the Topic ARN (not "PendingConfirmation")

### Sample Email Content
```
Subject: Order Fulfilled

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

## 🔍 Monitoring Quick Reference

### Check Everything at Once
```bash
bash monitor-all.sh
```
Takes ~5-10 seconds, shows everything

### Check Specific Service
```bash
# DynamoDB
aws dynamodb scan --table-name Orders --select COUNT --query 'Count' --output text

# S3
aws s3 ls s3://order-receipts --recursive

# SQS
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names All --output table

# Kinesis
aws kinesis describe-stream --stream-name order-stream --output table

# Lambda Logs
aws logs tail /aws/lambda/order-fulfillment --follow
```

---

## 🛠️ Testing the Complete Pipeline

### Test 1: Send Order → DynamoDB
```bash
# Send order
curl -X POST http://localhost:4566/restapis/[API_ID]/dev/_user_request_/order \
  -H "Content-Type: application/json" \
  -d '{"customerId":"TEST-001","items":[{"sku":"TEST","quantity":1,"price":99.99}],"shippingAddress":"Test"}'

# Check DynamoDB
aws dynamodb scan --table-name Orders --output table
```
✓ Order should appear in DynamoDB within 1-2 seconds

### Test 2: Check Receipt in S3
```bash
aws s3 ls s3://order-receipts --recursive
```
✓ Receipt file (ORDER-ID.json) should appear

### Test 3: Check Email Notification
- Check your email inbox at lreddy1@evoketechnologies.com
✓ Should receive notification email

### Test 4: Check Kinesis Event
```bash
SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text)
ITERATOR=$(aws kinesis get-shard-iterator --stream-name order-stream --shard-id "$SHARD_ID" --shard-iterator-type TRIM_HORIZON --query 'ShardIterator' --output text)
aws kinesis get-records --shard-iterator "$ITERATOR" --output json | python -m json.tool
```
✓ Order event should appear in stream

---

## 📋 Checklist

After completing setup, verify:

- [ ] Docker container running: `docker-compose ps`
- [ ] All AWS resources created: `bash monitor-all.sh`
- [ ] Lambda environment variables set: `aws lambda get-function-configuration --function-name order-fulfillment --query 'Environment.Variables' --output table`
- [ ] SNS subscription created: `aws sns list-subscriptions-by-topic --topic-arn [TOPIC_ARN] --output table`
- [ ] Email confirmation received (check inbox)
- [ ] Test order processed successfully
- [ ] Order in DynamoDB
- [ ] Receipt in S3
- [ ] Email notification received
- [ ] Kinesis event recorded

---

## 📚 Documentation Structure

```
MONITORING_README.md          ← Start here! Overview & getting started
├── QUICK_COMMANDS.txt        ← Quick reference for common commands
├── COMMANDS_REFERENCE.md     ← Detailed commands by service (100+ commands)
└── DEMO_MONITORING_GUIDE.md  ← Step-by-step demo walkthrough

Scripts:
├── monitor-all.sh           ← Run this for full report
├── monitor-interactive.sh   ← Run this for interactive menu
└── demo-test.sh            ← Send test order
```

---

## 🎯 Common Tasks

### Task: Send a Test Order
```bash
bash demo-test.sh
```

### Task: Check if Everything is Working
```bash
bash monitor-all.sh
```

### Task: Watch Logs in Real-Time
```bash
aws logs tail /aws/lambda/order-fulfillment --follow
```

### Task: View All Orders
```bash
aws dynamodb scan --table-name Orders --output table
```

### Task: Send Test Email
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns publish --topic-arn "$TOPIC_ARN" --subject "Test" --message "Test message"
```

### Task: Clear All Data
```bash
# DynamoDB
aws dynamodb delete-table --table-name Orders || true
aws dynamodb create-table --table-name Orders --attribute-definitions AttributeName=orderId,AttributeType=S --key-schema AttributeName=orderId,KeyType=HASH --billing-mode PAY_PER_REQUEST

# S3
aws s3 rm s3://order-receipts --recursive

# SQS
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs purge-queue --queue-url "$QUEUE_URL"
```

---

## 🐛 Troubleshooting

### Problem: Order not in DynamoDB
**Solution**: 
1. Check logs: `aws logs tail /aws/lambda/order-fulfillment --follow`
2. Check SQS: `aws sqs get-queue-attributes --queue-url [QUEUE_URL] --attribute-names All --output table`
3. Verify TOPIC_ARN: `aws lambda get-function-configuration --function-name order-fulfillment --query 'Environment.Variables' --output table`

### Problem: Not receiving emails
**Solution**:
1. Check SNS subscription: `aws sns list-subscriptions-by-topic --topic-arn [TOPIC_ARN] --output table`
2. Confirm subscription (check email for confirmation link)
3. Send test message: `aws sns publish --topic-arn [TOPIC_ARN] --subject "Test" --message "Test"`

### Problem: API not responding
**Solution**:
1. Check container: `docker-compose ps`
2. Check API Gateway: `aws apigatewayv2 get-apis --output table`
3. Check Lambda: `aws lambda list-functions --output table`

---

## 📞 Support Resources

1. **MONITORING_README.md** - Complete guide with all details
2. **COMMANDS_REFERENCE.md** - Copy-paste ready commands for every service
3. **DEMO_MONITORING_GUIDE.md** - Step-by-step walkthrough with examples
4. **QUICK_COMMANDS.txt** - Handy reference card
5. **monitor-all.sh** - Run for comprehensive report
6. **monitor-interactive.sh** - Interactive exploration menu

---

## 🎉 What You Can Now Do

✅ Send orders through the API  
✅ Automatically receive email notifications  
✅ Monitor all services with one command  
✅ View detailed logs in real-time  
✅ Query orders in DynamoDB  
✅ Check receipts in S3  
✅ Track events in Kinesis  
✅ Debug with comprehensive logging  

---

## 📝 Notes

- All services run locally on `http://localhost:4566`
- AWS credentials are mocked (safe for testing)
- Data persists in `./floci-data/` directory
- Email configuration is automatic
- No external AWS account needed

---

## Next Steps

1. ✅ Setup complete!
2. Run: `bash monitor-all.sh` to verify everything
3. Send test order: `bash demo-test.sh`
4. Check email for SNS notification
5. Explore with: `bash monitor-interactive.sh`
6. Review logs: `aws logs tail /aws/lambda/order-fulfillment --follow`

**Enjoy your fully functional order processing pipeline with email notifications!** 🚀

---

*For detailed commands, see COMMANDS_REFERENCE.md*  
*For step-by-step demo, see DEMO_MONITORING_GUIDE.md*  
*For quick reference, see QUICK_COMMANDS.txt*
