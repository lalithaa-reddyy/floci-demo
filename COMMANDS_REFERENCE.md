# AWS Services Monitoring Commands Reference

This guide provides commands to inspect all AWS services used in the Floci Order Pipeline demo.

**Prerequisites:** Set environment variables:
```bash
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566
```

---

## 1. DynamoDB - Orders Table

### View Table Status
```bash
aws dynamodb describe-table --table-name Orders --query 'Table.{Name:TableName,Status:TableStatus,Items:ItemCount,Size:TableSizeBytes}' --output table
```

### Count Total Orders
```bash
aws dynamodb scan --table-name Orders --select COUNT --query 'Count' --output text
```

### List All Orders (Summary)
```bash
aws dynamodb scan --table-name Orders --query 'Items[].orderId' --output text
```

### View All Orders (Full Details)
```bash
aws dynamodb scan --table-name Orders --output table
```

### View All Orders (JSON Format)
```bash
aws dynamodb scan --table-name Orders --output json | python -m json.tool
```

### Get Specific Order by ID
```bash
aws dynamodb get-item --table-name Orders --key '{"orderId":{"S":"ORDER-123"}}' --output json | python -m json.tool
```

### Query Orders by Customer ID
```bash
aws dynamodb query \
  --table-name Orders \
  --index-name CustomerIDIndex \
  --key-condition-expression "customerId = :cid" \
  --expression-attribute-values '{":cid":{"S":"CUST-001"}}' \
  --output table
```

---

## 2. S3 - Order Receipts Bucket

### List All Receipts
```bash
aws s3 ls s3://order-receipts --recursive
```

### Count Receipts
```bash
aws s3 ls s3://order-receipts --recursive | wc -l
```

### Get Latest Receipt Filename
```bash
aws s3 ls s3://order-receipts --recursive --query 'sort_by(Contents, &LastModified)[-1].Key' --output text
```

### View Specific Receipt (JSON)
```bash
aws s3 cp s3://order-receipts/ORDER-123.json - | python -m json.tool
```

### Download All Receipts
```bash
mkdir -p receipts
aws s3 sync s3://order-receipts . --local-dir receipts/
```

### Get Bucket Size
```bash
aws s3 ls s3://order-receipts --recursive --summarize --human-readable
```

### Get Receipt Metadata
```bash
aws s3api head-object --bucket order-receipts --key ORDER-123.json --output table
```

---

## 3. SQS - Orders Queue

### Get Queue URL
```bash
aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text
```

### View Queue Attributes
```bash
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names All --output table
```

### Check Approximate Messages
```bash
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages \
  --query 'Attributes.ApproximateNumberOfMessages' \
  --output text
```

### Receive Messages from Queue (Preview, doesn't delete)
```bash
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs receive-message --queue-url "$QUEUE_URL" --max-number-of-messages 10 --output json | python -m json.tool
```

### Purge Queue (Delete All Messages)
```bash
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs purge-queue --queue-url "$QUEUE_URL"
```

### Send Test Message to Queue
```bash
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs send-message --queue-url "$QUEUE_URL" --message-body '{"orderId":"TEST-001","customerId":"CUST-001"}'
```

---

## 4. SNS - Order Events Topic

### Get Topic ARN
```bash
aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text
```

### View Topic Attributes
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns get-topic-attributes --topic-arn "$TOPIC_ARN" --output table
```

### List Email Subscriptions
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --output table
```

### Get Subscription Status
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns list-subscriptions-by-topic \
  --topic-arn "$TOPIC_ARN" \
  --query 'Subscriptions[].{Endpoint:Endpoint,Status:SubscriptionArn}' \
  --output table
```

### Publish Test Message to SNS
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns publish \
  --topic-arn "$TOPIC_ARN" \
  --subject "Test Notification" \
  --message "This is a test message"
```

### Add Email Subscription
```bash
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text)
aws sns subscribe \
  --topic-arn "$TOPIC_ARN" \
  --protocol email \
  --notification-endpoint your-email@example.com
```

---

## 5. Kinesis - Order Stream

### Describe Stream
```bash
aws kinesis describe-stream --stream-name order-stream --output table
```

### Get Shard ID
```bash
aws kinesis describe-stream \
  --stream-name order-stream \
  --query 'StreamDescription.Shards[0].ShardId' \
  --output text
```

### Get Shard Iterator
```bash
SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text)
aws kinesis get-shard-iterator \
  --stream-name order-stream \
  --shard-id "$SHARD_ID" \
  --shard-iterator-type TRIM_HORIZON \
  --query 'ShardIterator' \
  --output text
```

### Get Records from Stream
```bash
SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text)
ITERATOR=$(aws kinesis get-shard-iterator --stream-name order-stream --shard-id "$SHARD_ID" --shard-iterator-type TRIM_HORIZON --query 'ShardIterator' --output text)
aws kinesis get-records --shard-iterator "$ITERATOR" --limit 10 --output json | python -m json.tool
```

### Count Events in Stream
```bash
SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text)
ITERATOR=$(aws kinesis get-shard-iterator --stream-name order-stream --shard-id "$SHARD_ID" --shard-iterator-type TRIM_HORIZON --query 'ShardIterator' --output text)
aws kinesis get-records --shard-iterator "$ITERATOR" --query 'length(Records)' --output text
```

---

## 6. Lambda Functions

### List All Lambda Functions
```bash
aws lambda list-functions --output table
```

### Get Function Configuration
```bash
aws lambda get-function-configuration --function-name order-fulfillment --output json | python -m json.tool
```

### Get Function Details
```bash
aws lambda get-function --function-name order-fulfillment --output json | python -m json.tool
```

### View Environment Variables
```bash
aws lambda get-function-configuration --function-name order-fulfillment --query 'Environment.Variables' --output table
```

### Get Function Code
```bash
aws lambda get-function --function-name order-fulfillment --query 'Code' --output json
```

### Invoke Function (Synchronous)
```bash
aws lambda invoke \
  --function-name order-fulfillment \
  --payload '{"Records":[{"body":"{\"orderId\":\"TEST-123\"}"}]}' \
  /tmp/response.json
cat /tmp/response.json
```

### Update Function Configuration
```bash
aws lambda update-function-configuration \
  --function-name order-fulfillment \
  --environment Variables="{TOPIC_ARN=arn:aws:sns:us-east-1:123456789012:order-events}"
```

### Get Function Metrics
```bash
aws cloudwatch get-metric-statistics \
  --namespace AWS/Lambda \
  --metric-name Invocations \
  --dimensions Name=FunctionName,Value=order-fulfillment \
  --start-time 2024-01-01T00:00:00Z \
  --end-time 2024-12-31T23:59:59Z \
  --period 3600 \
  --statistics Sum
```

---

## 7. CloudWatch Logs

### List Log Groups
```bash
aws logs describe-log-groups --output table
```

### List Log Streams
```bash
aws logs describe-log-streams --log-group-name /aws/lambda/order-fulfillment --output table
```

### Get Latest Log Stream
```bash
aws logs describe-log-streams \
  --log-group-name /aws/lambda/order-fulfillment \
  --order-by LastEventTime \
  --descending \
  --max-items 1 \
  --query 'logStreams[0].logStreamName' \
  --output text
```

### View Log Events
```bash
aws logs get-log-events \
  --log-group-name /aws/lambda/order-fulfillment \
  --log-stream-name '2024/01/15/[$LATEST]abc123' \
  --limit 50 \
  --output table
```

### Watch Logs in Real-Time (Tail)
```bash
aws logs tail /aws/lambda/order-fulfillment --follow
```

### Filter Logs for Errors
```bash
aws logs filter-log-events \
  --log-group-name /aws/lambda/order-fulfillment \
  --filter-pattern "ERROR" \
  --output table
```

### Get Log Statistics
```bash
aws logs describe-log-groups --query 'logGroups[].{Name:logGroupName,Bytes:storedBytes,Streams:retentionInDays}' --output table
```

---

## 8. API Gateway

### List All APIs
```bash
aws apigatewayv2 get-apis --output table
```

### Get API Details
```bash
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
aws apigatewayv2 get-api --api-id "$API_ID" --output json | python -m json.tool
```

### List Routes
```bash
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
aws apigatewayv2 get-routes --api-id "$API_ID" --output table
```

### List Integrations
```bash
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
aws apigatewayv2 get-integrations --api-id "$API_ID" --output table
```

### List Stages
```bash
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
aws apigatewayv2 get-stages --api-id "$API_ID" --output table
```

### Test API Endpoint
```bash
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
curl -X POST "http://localhost:4566/restapis/$API_ID/dev/_user_request_/order" \
  -H "Content-Type: application/json" \
  -d '{"customerId":"CUST-001","items":[{"sku":"TEST","quantity":1,"price":99.99}],"shippingAddress":"Test"}'
```

---

## 9. IAM Roles and Policies

### List All Roles
```bash
aws iam list-roles --output table
```

### Get Role Details
```bash
aws iam get-role --role-name lambda-role --output json | python -m json.tool
```

### List Attached Policies
```bash
aws iam list-attached-role-policies --role-name lambda-role --output table
```

### Get Inline Policies
```bash
aws iam list-role-policies --role-name lambda-role --output table
```

### View Policy Details
```bash
aws iam get-role-policy \
  --role-name lambda-role \
  --policy-name lambda-policy \
  --output json | python -m json.tool
```

---

## Quick Commands for Common Tasks

### Send a Test Order
```bash
curl -X POST "http://localhost:4566/restapis/$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)/dev/_user_request_/order" \
  -H "Content-Type: application/json" \
  -d '{
    "customerId": "CUST-TEST",
    "items": [{"sku": "ITEM-A", "quantity": 2, "price": 49.99}],
    "shippingAddress": "Test Address"
  }'
```

### Check Everything at Once
```bash
bash monitor-all.sh
```

### Clear All Data (Dangerous - Remove Everything)
```bash
# Clear DynamoDB
aws dynamodb delete-table --table-name Orders || true
aws dynamodb create-table --table-name Orders --attribute-definitions AttributeName=orderId,AttributeType=S --key-schema AttributeName=orderId,KeyType=HASH --billing-mode PAY_PER_REQUEST

# Clear S3
aws s3 rm s3://order-receipts --recursive

# Clear SQS
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs purge-queue --queue-url "$QUEUE_URL"

# Clear Kinesis records (Note: You need to delete and recreate the stream)
# aws kinesis delete-stream --stream-name order-stream
# aws kinesis create-stream --stream-name order-stream --shard-count 1
```

---

## Environment Variable Setup

To make these commands easier, create a script to set up variables:

```bash
# Save as setup-env.sh
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566
export TABLE_NAME=Orders
export BUCKET_NAME=order-receipts
export QUEUE_NAME=orders-queue
export STREAM_NAME=order-stream
export TOPIC_NAME=order-events
export API_ENDPOINT="http://localhost:4566/restapis"
```

Then use:
```bash
source setup-env.sh
```

---

## Helpful Tips

1. **Format Output**: Add `--output table` or `--output json` to any command
2. **Filter Results**: Use `--query` with JMESPath expressions
3. **Pretty Print JSON**: Pipe to `python -m json.tool`
4. **Tail Logs**: Use `aws logs tail <log-group> --follow`
5. **List All Resources**: Most `list-*` commands show all items of that type
6. **Check Errors**: Look in CloudWatch logs when something doesn't work
7. **Test SNS**: Check your email for subscription confirmation

