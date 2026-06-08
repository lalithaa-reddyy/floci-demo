#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "========================================="
echo "     Floci Order Pipeline - Monitor All"
echo "========================================="
echo ""

# Configuration
TABLE_NAME="Orders"
BUCKET_NAME="order-receipts"
QUEUE_NAME="orders-queue"
STREAM_NAME="order-stream"
TOPIC_NAME="order-events"

# ============================================
# 1. DynamoDB Monitoring
# ============================================
echo "========================================="
echo "1. DYNAMODB - Orders Table"
echo "========================================="
echo ""

echo "📊 Table Status:"
aws dynamodb describe-table \
  --table-name "$TABLE_NAME" \
  --query 'Table.{TableName:TableName,TableStatus:TableStatus,ItemCount:ItemCount,Size:TableSizeBytes}' \
  --output table

echo ""
echo "📋 All Orders:"
ORDER_COUNT=$(aws dynamodb scan \
  --table-name "$TABLE_NAME" \
  --select COUNT \
  --query 'Count' \
  --output text)
echo "Total Orders: $ORDER_COUNT"

if [ "$ORDER_COUNT" -gt 0 ]; then
  echo ""
  echo "Order Details:"
  aws dynamodb scan \
    --table-name "$TABLE_NAME" \
    --query 'Items' \
    --output table
fi

echo ""
echo "✨ Sample Order (JSON):"
if [ "$ORDER_COUNT" -gt 0 ]; then
  aws dynamodb scan \
    --table-name "$TABLE_NAME" \
    --limit 1 \
    --query 'Items[0]' \
    --output json | python -m json.tool 2>/dev/null || aws dynamodb scan --table-name "$TABLE_NAME" --limit 1 --query 'Items[0]' --output json
fi

# ============================================
# 2. S3 Bucket Monitoring
# ============================================
echo ""
echo "========================================="
echo "2. S3 - Order Receipts"
echo "========================================="
echo ""

echo "🪣 Bucket Contents:"
RECEIPT_COUNT=$(aws s3 ls s3://$BUCKET_NAME --recursive | wc -l)
echo "Total Receipts: $RECEIPT_COUNT"

if [ "$RECEIPT_COUNT" -gt 0 ]; then
  echo ""
  echo "Receipts:"
  aws s3 ls s3://$BUCKET_NAME --recursive

  echo ""
  echo "📄 Sample Receipt (latest):"
  LATEST_RECEIPT=$(aws s3 ls s3://$BUCKET_NAME --recursive --query 'sort_by(Contents, &LastModified)[-1].Key' --output text)
  if [ ! -z "$LATEST_RECEIPT" ]; then
    echo "File: $LATEST_RECEIPT"
    echo ""
    aws s3 cp s3://$BUCKET_NAME/$LATEST_RECEIPT - | python -m json.tool 2>/dev/null || aws s3 cp s3://$BUCKET_NAME/$LATEST_RECEIPT -
  fi
fi

# ============================================
# 3. SQS Queue Monitoring
# ============================================
echo ""
echo "========================================="
echo "3. SQS - Orders Queue"
echo "========================================="
echo ""

QUEUE_URL=$(aws sqs get-queue-url --queue-name $QUEUE_NAME --query 'QueueUrl' --output text 2>/dev/null || echo "")
if [ ! -z "$QUEUE_URL" ]; then
  echo "Queue URL: $QUEUE_URL"
  echo ""

  echo "📬 Queue Attributes:"
  aws sqs get-queue-attributes \
    --queue-url "$QUEUE_URL" \
    --attribute-names All \
    --query 'Attributes.{ApproximateNumberOfMessages:ApproximateNumberOfMessages,ApproximateNumberOfMessagesNotVisible:ApproximateNumberOfMessagesNotVisible,ApproximateNumberOfMessagesDelayed:ApproximateNumberOfMessagesDelayed,VisibilityTimeout:VisibilityTimeout,MessageRetentionPeriod:MessageRetentionPeriod}' \
    --output table

  echo ""
  echo "📧 Messages in Queue:"
  aws sqs receive-message \
    --queue-url "$QUEUE_URL" \
    --max-number-of-messages 10 \
    --query 'Messages[].{MessageId:MessageId,Body:Body,ReceiptHandle:ReceiptHandle}' \
    --output table 2>/dev/null || echo "No messages in queue"
fi

# ============================================
# 4. SNS Topic Monitoring
# ============================================
echo ""
echo "========================================="
echo "4. SNS - Order Events Topic"
echo "========================================="
echo ""

TOPIC_ARN=$(aws sns list-topics --query "Topics[?contains(TopicArn, \`$TOPIC_NAME\`)].TopicArn" --output text 2>/dev/null || echo "")
if [ ! -z "$TOPIC_ARN" ]; then
  echo "Topic ARN: $TOPIC_ARN"
  echo ""

  echo "📢 Topic Attributes:"
  aws sns get-topic-attributes \
    --topic-arn "$TOPIC_ARN" \
    --query 'Attributes.{DisplayName:DisplayName,SubscriptionsPending:SubscriptionsPending,SubscriptionsConfirmed:SubscriptionsConfirmed,SubscriptionsDeleted:SubscriptionsDeleted}' \
    --output table

  echo ""
  echo "📧 Email Subscriptions:"
  aws sns list-subscriptions-by-topic \
    --topic-arn "$TOPIC_ARN" \
    --query 'Subscriptions[].{Protocol:Protocol,Endpoint:Endpoint,Status:SubscriptionArn}' \
    --output table
fi

# ============================================
# 5. Kinesis Stream Monitoring
# ============================================
echo ""
echo "========================================="
echo "5. KINESIS - Order Events Stream"
echo "========================================="
echo ""

echo "🔄 Stream Status:"
STREAM_STATUS=$(aws kinesis describe-stream \
  --stream-name "$STREAM_NAME" \
  --query 'StreamDescription.{StreamName:StreamName,StreamStatus:StreamStatus,StreamARN:StreamARN,CreationTimestamp:CreationTimestamp}' \
  --output table 2>/dev/null || echo "Stream not found")
echo "$STREAM_STATUS"

echo ""
echo "📊 Stream Details:"
aws kinesis describe-stream \
  --stream-name "$STREAM_NAME" \
  --query 'StreamDescription.{Shards:Shards,RetentionPeriod:RetentionPeriod,EnhancedMonitoring:EnhancedMonitoring}' \
  --output json 2>/dev/null | python -m json.tool 2>/dev/null || echo ""

# Get shard ID and records
SHARD_ID=$(aws kinesis describe-stream \
  --stream-name "$STREAM_NAME" \
  --query 'StreamDescription.Shards[0].ShardId' \
  --output text 2>/dev/null || echo "")

if [ ! -z "$SHARD_ID" ]; then
  echo ""
  echo "📝 Recent Events:"
  SHARD_ITERATOR=$(aws kinesis get-shard-iterator \
    --stream-name "$STREAM_NAME" \
    --shard-id "$SHARD_ID" \
    --shard-iterator-type TRIM_HORIZON \
    --query 'ShardIterator' \
    --output text 2>/dev/null || echo "")

  if [ ! -z "$SHARD_ITERATOR" ]; then
    RECORDS=$(aws kinesis get-records --shard-iterator "$SHARD_ITERATOR" --limit 10 --query 'Records' --output json 2>/dev/null || echo "")
    if [ ! -z "$RECORDS" ]; then
      echo "$RECORDS" | python -m json.tool 2>/dev/null || echo "$RECORDS"
    fi
  fi
fi

# ============================================
# 6. Lambda Functions Monitoring
# ============================================
echo ""
echo "========================================="
echo "6. LAMBDA - Functions"
echo "========================================="
echo ""

echo "📋 Lambda Functions:"
aws lambda list-functions \
  --query 'Functions[].{FunctionName:FunctionName,Runtime:Runtime,Handler:Handler,LastModified:LastModified,CodeSha256:CodeSha256}' \
  --output table

echo ""
echo "⚙️  order-processor Configuration:"
aws lambda get-function-configuration \
  --function-name order-processor \
  --query '{FunctionName:FunctionName,Runtime:Runtime,Handler:Handler,Timeout:Timeout,MemorySize:MemorySize,Environment:Environment.Variables,Role:Role}' \
  --output json 2>/dev/null | python -m json.tool 2>/dev/null || echo "Function not found"

echo ""
echo "⚙️  order-fulfillment Configuration:"
aws lambda get-function-configuration \
  --function-name order-fulfillment \
  --query '{FunctionName:FunctionName,Runtime:Runtime,Handler:Handler,Timeout:Timeout,MemorySize:MemorySize,Environment:Environment.Variables,Role:Role}' \
  --output json 2>/dev/null | python -m json.tool 2>/dev/null || echo "Function not found"

# ============================================
# 7. CloudWatch Logs
# ============================================
echo ""
echo "========================================="
echo "7. CLOUDWATCH LOGS"
echo "========================================="
echo ""

echo "📊 Log Groups:"
aws logs describe-log-groups \
  --query 'logGroups[].{LogGroupName:logGroupName,CreationTime:creationTime,StoredBytes:storedBytes}' \
  --output table

echo ""
echo "🔍 Latest Logs (order-fulfillment):"
LOG_GROUP="/aws/lambda/order-fulfillment"
LATEST_LOG_STREAM=$(aws logs describe-log-streams \
  --log-group-name "$LOG_GROUP" \
  --order-by LastEventTime \
  --descending \
  --max-items 1 \
  --query 'logStreams[0].logStreamName' \
  --output text 2>/dev/null || echo "")

if [ ! -z "$LATEST_LOG_STREAM" ] && [ "$LATEST_LOG_STREAM" != "None" ]; then
  echo "Latest Log Stream: $LATEST_LOG_STREAM"
  echo ""
  aws logs get-log-events \
    --log-group-name "$LOG_GROUP" \
    --log-stream-name "$LATEST_LOG_STREAM" \
    --limit 20 \
    --query 'events[].{timestamp:timestamp,message:message}' \
    --output table
else
  echo "No logs found for order-fulfillment"
fi

echo ""
echo "🔍 Latest Logs (order-processor):"
LOG_GROUP_PROCESSOR="/aws/lambda/order-processor"
LATEST_LOG_STREAM_PROCESSOR=$(aws logs describe-log-streams \
  --log-group-name "$LOG_GROUP_PROCESSOR" \
  --order-by LastEventTime \
  --descending \
  --max-items 1 \
  --query 'logStreams[0].logStreamName' \
  --output text 2>/dev/null || echo "")

if [ ! -z "$LATEST_LOG_STREAM_PROCESSOR" ] && [ "$LATEST_LOG_STREAM_PROCESSOR" != "None" ]; then
  echo "Latest Log Stream: $LATEST_LOG_STREAM_PROCESSOR"
  echo ""
  aws logs get-log-events \
    --log-group-name "$LOG_GROUP_PROCESSOR" \
    --log-stream-name "$LATEST_LOG_STREAM_PROCESSOR" \
    --limit 20 \
    --query 'events[].{timestamp:timestamp,message:message}' \
    --output table
else
  echo "No logs found for order-processor"
fi

# ============================================
# 8. API Gateway
# ============================================
echo ""
echo "========================================="
echo "8. API GATEWAY"
echo "========================================="
echo ""

echo "📡 APIs:"
aws apigatewayv2 get-apis \
  --query 'Items[].{Name:Name,ApiId:ApiId,ProtocolType:ProtocolType,CreatedDate:CreatedDate}' \
  --output table

API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null || echo "")
if [ ! -z "$API_ID" ] && [ "$API_ID" != "None" ]; then
  echo ""
  echo "📍 Routes:"
  aws apigatewayv2 get-routes \
    --api-id "$API_ID" \
    --query 'Items[].{RouteKey:RouteKey,RouteId:RouteId,Target:Target}' \
    --output table
fi

# ============================================
# 9. Summary
# ============================================
echo ""
echo "========================================="
echo "SUMMARY"
echo "========================================="
echo ""
echo "✅ DynamoDB Orders: $ORDER_COUNT"
echo "✅ S3 Receipts: $RECEIPT_COUNT"
if [ ! -z "$QUEUE_URL" ]; then
  echo "✅ SQS Queue URL: $QUEUE_URL"
fi
if [ ! -z "$TOPIC_ARN" ]; then
  echo "✅ SNS Topic: $TOPIC_ARN"
fi
if [ ! -z "$SHARD_ID" ]; then
  echo "✅ Kinesis Stream: $STREAM_NAME"
fi
if [ ! -z "$API_ID" ]; then
  echo "✅ API Gateway ID: $API_ID"
fi
echo ""
echo "========================================="
echo "Done!"
echo "========================================="
