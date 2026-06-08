#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

# Configuration
API_ENDPOINT="http://localhost:4566/restapis"
QUEUE_NAME="orders-queue"
TABLE_NAME="Orders"
BUCKET_NAME="order-receipts"
STREAM_NAME="order-stream"

echo "========================================="
echo "Testing Floci Order Processing Pipeline"
echo "========================================="
echo ""

# Test 1: Check Floci connectivity
echo "Test 1: Checking Floci connectivity..."
if ! curl -s http://localhost:4566 > /dev/null 2>&1; then
  echo "ERROR: Cannot reach Floci endpoint. Is the container running?"
  echo "Run: docker-compose up -d"
  exit 1
fi
echo "✓ Floci is reachable"
echo ""

# Test 2: Check SQS Queue
echo "Test 2: Checking SQS Queue..."
QUEUE_URL=$(aws sqs get-queue-url --queue-name $QUEUE_NAME --query 'QueueUrl' --output text 2>/dev/null || echo "")
if [ -z "$QUEUE_URL" ]; then
  echo "ERROR: Queue not found. Running setup..."
  bash init-scripts/01-setup.sh
  QUEUE_URL=$(aws sqs get-queue-url --queue-name $QUEUE_NAME --query 'QueueUrl' --output text)
fi
echo "✓ Queue found: $QUEUE_URL"
echo ""

# Test 3: Check DynamoDB Table
echo "Test 3: Checking DynamoDB Table..."
TABLE_STATUS=$(aws dynamodb describe-table --table-name $TABLE_NAME --query 'Table.TableStatus' --output text 2>/dev/null || echo "")
if [ "$TABLE_STATUS" != "ACTIVE" ]; then
  echo "ERROR: DynamoDB table not active. Status: $TABLE_STATUS"
  exit 1
fi
echo "✓ DynamoDB table is active"
echo ""

# Test 4: Check S3 Bucket
echo "Test 4: Checking S3 Bucket..."
aws s3 ls s3://$BUCKET_NAME > /dev/null 2>&1
if [ $? -eq 0 ]; then
  echo "✓ S3 bucket exists"
else
  echo "ERROR: S3 bucket not found"
  exit 1
fi
echo ""

# Test 5: Check Kinesis Stream
echo "Test 5: Checking Kinesis Stream..."
STREAM_STATUS=$(aws kinesis describe-stream --stream-name $STREAM_NAME --query 'StreamDescription.StreamStatus' --output text 2>/dev/null || echo "")
if [ "$STREAM_STATUS" != "ACTIVE" ]; then
  echo "ERROR: Kinesis stream not active. Status: $STREAM_STATUS"
  exit 1
fi
echo "✓ Kinesis stream is active"
echo ""

# Test 6: Get API Gateway ID
echo "Test 6: Getting API Gateway..."
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null || echo "")
if [ -z "$API_ID" ] || [ "$API_ID" = "None" ]; then
  echo "WARNING: API Gateway not found. Lambda functions may not be accessible via HTTP."
  echo "You can still trigger them manually or via other means."
else
  echo "✓ API Gateway found: $API_ID"
fi
echo ""

# Test 7: Send a test order
echo "Test 7: Sending a test order..."
ORDER_PAYLOAD='{
  "customerId": "CUST-001",
  "items": [
    {
      "sku": "ITEM-A",
      "quantity": 2,
      "price": 49.99
    },
    {
      "sku": "ITEM-B",
      "quantity": 1,
      "price": 19.99
    }
  ],
  "shippingAddress": "123 Main St, Hyderabad, India"
}'

if [ ! -z "$API_ID" ] && [ "$API_ID" != "None" ]; then
  RESPONSE=$(curl -s -X POST \
    "$API_ENDPOINT/$API_ID/dev/_user_request_/order" \
    -H "Content-Type: application/json" \
    -d "$ORDER_PAYLOAD")

  echo "Response: $RESPONSE"

  ORDER_ID=$(echo "$RESPONSE" | grep -o '"orderId":"[^"]*' | cut -d'"' -f4 || echo "")
  if [ ! -z "$ORDER_ID" ]; then
    echo "✓ Order submitted successfully"
    echo "  Order ID: $ORDER_ID"
  else
    echo "WARNING: Could not parse order ID from response"
  fi
else
  echo "SKIPPED: API Gateway not available"
fi
echo ""

# Test 8: Check SQS messages
echo "Test 8: Checking SQS Queue for messages..."
sleep 2
MESSAGE_COUNT=$(aws sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names ApproximateNumberOfMessages \
  --query 'Attributes.ApproximateNumberOfMessages' \
  --output text)

echo "Messages in queue: $MESSAGE_COUNT"
echo ""

# Test 9: Check DynamoDB for orders
echo "Test 9: Checking DynamoDB for fulfilled orders..."
ORDER_COUNT=$(aws dynamodb scan \
  --table-name $TABLE_NAME \
  --select COUNT \
  --query 'Count' \
  --output text)

echo "Orders in DynamoDB: $ORDER_COUNT"

if [ "$ORDER_COUNT" -gt 0 ]; then
  echo "✓ Orders found in DynamoDB"
  echo ""
  echo "Orders:"
  aws dynamodb scan \
    --table-name $TABLE_NAME \
    --query 'Items[].orderId' \
    --output text | tr '\t' '\n'
else
  echo "No orders yet (processing may still be in progress)"
fi
echo ""

# Test 10: Check S3 for receipts
echo "Test 10: Checking S3 for order receipts..."
RECEIPT_COUNT=$(aws s3 ls s3://$BUCKET_NAME --recursive --query 'length(Contents)' --output text 2>/dev/null || echo "0")

echo "Receipts in S3: $RECEIPT_COUNT"

if [ "$RECEIPT_COUNT" -gt 0 ]; then
  echo "✓ Receipts found in S3"
  echo ""
  echo "Receipts:"
  aws s3 ls s3://$BUCKET_NAME --recursive --query 'Contents[].Key' --output text | tr '\t' '\n'
else
  echo "No receipts yet (processing may still be in progress)"
fi
echo ""

# Test 11: Check SNS subscriptions
echo "Test 11: Checking SNS Topic..."
TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text 2>/dev/null || echo "")
if [ ! -z "$TOPIC_ARN" ]; then
  echo "✓ SNS Topic found: $TOPIC_ARN"

  # Get subscriptions
  SUBSCRIPTIONS=$(aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --query 'Subscriptions' --output text 2>/dev/null || echo "")
  if [ ! -z "$SUBSCRIPTIONS" ]; then
    echo "✓ Email subscriptions:"
    aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --query 'Subscriptions[].{Protocol:Protocol,Endpoint:Endpoint,Status:SubscriptionArn}' --output table 2>/dev/null || true
  else
    echo "No subscriptions found"
  fi
else
  echo "SNS topic 'order-events' not found"
fi
echo ""

# Test 12: Check Kinesis events
echo "Test 12: Checking Kinesis for events..."
SHARD_ID=$(aws kinesis describe-stream \
  --stream-name $STREAM_NAME \
  --query 'StreamDescription.Shards[0].ShardId' \
  --output text 2>/dev/null || echo "")

if [ ! -z "$SHARD_ID" ] && [ "$SHARD_ID" != "None" ]; then
  SHARD_ITERATOR=$(aws kinesis get-shard-iterator \
    --stream-name $STREAM_NAME \
    --shard-id "$SHARD_ID" \
    --shard-iterator-type TRIM_HORIZON \
    --query 'ShardIterator' \
    --output text)

  if [ ! -z "$SHARD_ITERATOR" ]; then
    RECORDS=$(aws kinesis get-records --shard-iterator "$SHARD_ITERATOR" --query 'Records' --output text)
    RECORD_COUNT=$(echo "$RECORDS" | wc -w)
    echo "Events in Kinesis: $RECORD_COUNT"
  else
    echo "Could not get shard iterator"
  fi
else
  echo "Could not get shard ID"
fi
echo ""

# Test 13: Sample DynamoDB record
if [ "$ORDER_COUNT" -gt 0 ]; then
  echo "Test 13: Sample DynamoDB record..."
  echo ""
  FIRST_ORDER=$(aws dynamodb scan \
    --table-name $TABLE_NAME \
    --limit 1 \
    --query 'Items[0]' \
    --output json)
  echo "$FIRST_ORDER" | python -m json.tool 2>/dev/null || echo "$FIRST_ORDER"
  echo ""
fi

echo "========================================="
echo "Testing Complete!"
echo "========================================="
echo ""
echo "Next steps:"
echo "  1. Check CloudWatch logs: aws logs describe-log-groups"
echo "  2. Query DynamoDB: aws dynamodb scan --table-name Orders"
echo "  3. List S3 receipts: aws s3 ls s3://order-receipts/"
echo "  4. Monitor Kinesis: aws kinesis describe-stream --stream-name order-stream"
