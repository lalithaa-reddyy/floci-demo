#!/bin/bash

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

show_menu() {
  echo ""
  echo -e "${BLUE}=========================================${NC}"
  echo -e "${GREEN}  Floci Order Pipeline - Interactive Monitor${NC}"
  echo -e "${BLUE}=========================================${NC}"
  echo ""
  echo -e "${YELLOW}DynamoDB:${NC}"
  echo "  1. View Orders Count"
  echo "  2. List All Orders"
  echo "  3. View Latest Order"
  echo "  4. View Specific Order"
  echo ""
  echo -e "${YELLOW}S3:${NC}"
  echo "  5. List Receipts"
  echo "  6. View Latest Receipt"
  echo "  7. Get Bucket Size"
  echo ""
  echo -e "${YELLOW}SQS:${NC}"
  echo "  8. Check Queue Status"
  echo "  9. View Queue Messages"
  echo " 10. Purge Queue"
  echo ""
  echo -e "${YELLOW}SNS:${NC}"
  echo " 11. View Topic Details"
  echo " 12. List Email Subscriptions"
  echo " 13. Send Test Message"
  echo ""
  echo -e "${YELLOW}Kinesis:${NC}"
  echo " 14. View Stream Status"
  echo " 15. Get Recent Events"
  echo ""
  echo -e "${YELLOW}Lambda:${NC}"
  echo " 16. List Functions"
  echo " 17. View Function Configuration"
  echo " 18. View Latest Logs"
  echo ""
  echo -e "${YELLOW}API Gateway:${NC}"
  echo " 19. View API Details"
  echo " 20. Test API Endpoint"
  echo ""
  echo -e "${YELLOW}Summary:${NC}"
  echo " 21. Show Full Summary"
  echo ""
  echo -e "${YELLOW}Utility:${NC}"
  echo " 22. Send Test Order"
  echo " 23. Clear All Data"
  echo "  0. Exit"
  echo ""
  echo -n "Choose an option: "
}

# DynamoDB Functions
dynamodb_count() {
  echo -e "\n${BLUE}📊 Total Orders in DynamoDB:${NC}"
  COUNT=$(aws dynamodb scan --table-name Orders --select COUNT --query 'Count' --output text)
  echo -e "${GREEN}$COUNT orders${NC}"
}

dynamodb_list() {
  echo -e "\n${BLUE}📋 All Orders:${NC}"
  aws dynamodb scan --table-name Orders --output table
}

dynamodb_latest() {
  echo -e "\n${BLUE}✨ Latest Order:${NC}"
  aws dynamodb scan --table-name Orders --limit 1 --query 'Items[0]' --output json | python -m json.tool 2>/dev/null || echo "No orders found"
}

dynamodb_specific() {
  echo -n "Enter Order ID: "
  read ORDER_ID
  echo -e "\n${BLUE}📄 Order Details:${NC}"
  aws dynamodb get-item --table-name Orders --key "{\"orderId\":{\"S\":\"$ORDER_ID\"}}" --output json | python -m json.tool 2>/dev/null || echo "Order not found"
}

# S3 Functions
s3_list() {
  echo -e "\n${BLUE}🪣 Order Receipts:${NC}"
  aws s3 ls s3://order-receipts --recursive --human-readable --summarize
}

s3_latest() {
  echo -e "\n${BLUE}📄 Latest Receipt:${NC}"
  LATEST=$(aws s3 ls s3://order-receipts --recursive --query 'sort_by(Contents, &LastModified)[-1].Key' --output text 2>/dev/null)
  if [ ! -z "$LATEST" ]; then
    echo "File: $LATEST"
    echo ""
    aws s3 cp s3://order-receipts/$LATEST - | python -m json.tool 2>/dev/null || echo "Could not parse receipt"
  else
    echo "No receipts found"
  fi
}

s3_size() {
  echo -e "\n${BLUE}📊 Bucket Size:${NC}"
  aws s3 ls s3://order-receipts --recursive --summarize --human-readable
}

# SQS Functions
sqs_status() {
  echo -e "\n${BLUE}📬 SQS Queue Status:${NC}"
  QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text 2>/dev/null)
  if [ ! -z "$QUEUE_URL" ]; then
    aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names All --output table
  else
    echo "Queue not found"
  fi
}

sqs_messages() {
  echo -e "\n${BLUE}📧 Queue Messages:${NC}"
  QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text 2>/dev/null)
  if [ ! -z "$QUEUE_URL" ]; then
    MESSAGES=$(aws sqs receive-message --queue-url "$QUEUE_URL" --max-number-of-messages 10 --output json 2>/dev/null)
    if [ ! -z "$MESSAGES" ]; then
      echo "$MESSAGES" | python -m json.tool 2>/dev/null || echo "No messages"
    else
      echo "No messages in queue"
    fi
  fi
}

sqs_purge() {
  echo -e "\n${RED}⚠️  Purging queue...${NC}"
  QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text 2>/dev/null)
  if [ ! -z "$QUEUE_URL" ]; then
    aws sqs purge-queue --queue-url "$QUEUE_URL"
    echo -e "${GREEN}✓ Queue purged${NC}"
  fi
}

# SNS Functions
sns_details() {
  echo -e "\n${BLUE}📢 SNS Topic Details:${NC}"
  TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text 2>/dev/null)
  if [ ! -z "$TOPIC_ARN" ]; then
    echo "Topic ARN: $TOPIC_ARN"
    echo ""
    aws sns get-topic-attributes --topic-arn "$TOPIC_ARN" --output table
  else
    echo "Topic not found"
  fi
}

sns_subscriptions() {
  echo -e "\n${BLUE}📧 Email Subscriptions:${NC}"
  TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text 2>/dev/null)
  if [ ! -z "$TOPIC_ARN" ]; then
    aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --output table
  else
    echo "Topic not found"
  fi
}

sns_test() {
  echo -e "\n${BLUE}Sending test message...${NC}"
  TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text 2>/dev/null)
  if [ ! -z "$TOPIC_ARN" ]; then
    aws sns publish --topic-arn "$TOPIC_ARN" --subject "Test Message" --message "This is a test notification from the monitoring script"
    echo -e "${GREEN}✓ Test message sent${NC}"
  else
    echo "Topic not found"
  fi
}

# Kinesis Functions
kinesis_status() {
  echo -e "\n${BLUE}🔄 Kinesis Stream Status:${NC}"
  aws kinesis describe-stream --stream-name order-stream --output table
}

kinesis_events() {
  echo -e "\n${BLUE}📝 Recent Kinesis Events:${NC}"
  SHARD_ID=$(aws kinesis describe-stream --stream-name order-stream --query 'StreamDescription.Shards[0].ShardId' --output text 2>/dev/null)
  if [ ! -z "$SHARD_ID" ]; then
    ITERATOR=$(aws kinesis get-shard-iterator --stream-name order-stream --shard-id "$SHARD_ID" --shard-iterator-type TRIM_HORIZON --query 'ShardIterator' --output text)
    if [ ! -z "$ITERATOR" ]; then
      aws kinesis get-records --shard-iterator "$ITERATOR" --limit 10 --output json | python -m json.tool 2>/dev/null || echo "No events"
    fi
  else
    echo "Stream not found"
  fi
}

# Lambda Functions
lambda_list() {
  echo -e "\n${BLUE}📋 Lambda Functions:${NC}"
  aws lambda list-functions --query 'Functions[].{Name:FunctionName,Runtime:Runtime,Memory:MemorySize}' --output table
}

lambda_config() {
  echo -n "Enter Function Name (order-processor or order-fulfillment): "
  read FUNC_NAME
  echo -e "\n${BLUE}⚙️  Function Configuration:${NC}"
  aws lambda get-function-configuration --function-name "$FUNC_NAME" --output json | python -m json.tool 2>/dev/null || echo "Function not found"
}

lambda_logs() {
  echo -e "\n${BLUE}📊 Latest Logs (order-fulfillment):${NC}"
  LOG_GROUP="/aws/lambda/order-fulfillment"
  STREAM=$(aws logs describe-log-streams --log-group-name "$LOG_GROUP" --order-by LastEventTime --descending --max-items 1 --query 'logStreams[0].logStreamName' --output text 2>/dev/null)
  if [ ! -z "$STREAM" ] && [ "$STREAM" != "None" ]; then
    aws logs get-log-events --log-group-name "$LOG_GROUP" --log-stream-name "$STREAM" --limit 20 --output table
  else
    echo "No logs found"
  fi
}

# API Gateway Functions
api_details() {
  echo -e "\n${BLUE}📡 API Gateway Details:${NC}"
  API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null)
  if [ ! -z "$API_ID" ] && [ "$API_ID" != "None" ]; then
    echo "API ID: $API_ID"
    echo ""
    echo -e "${BLUE}Routes:${NC}"
    aws apigatewayv2 get-routes --api-id "$API_ID" --output table
  else
    echo "API not found"
  fi
}

api_test() {
  API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null)
  if [ ! -z "$API_ID" ] && [ "$API_ID" != "None" ]; then
    echo -e "\n${BLUE}Testing API Endpoint:${NC}"
    echo "POST http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
    echo ""

    RESPONSE=$(curl -s -X POST "http://localhost:4566/restapis/$API_ID/dev/_user_request_/order" \
      -H "Content-Type: application/json" \
      -d '{"customerId":"CUST-TEST","items":[{"sku":"TEST","quantity":1,"price":99.99}],"shippingAddress":"Test Address"}')

    echo -e "${BLUE}Response:${NC}"
    echo "$RESPONSE" | python -m json.tool 2>/dev/null || echo "$RESPONSE"
  else
    echo "API not found"
  fi
}

# Utility Functions
send_test_order() {
  echo -e "\n${BLUE}Sending test order...${NC}"
  echo -n "Customer ID (default: CUST-$(date +%s)): "
  read CUST_ID
  CUST_ID=${CUST_ID:-CUST-$(date +%s)}

  API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null)
  if [ ! -z "$API_ID" ]; then
    RESPONSE=$(curl -s -X POST "http://localhost:4566/restapis/$API_ID/dev/_user_request_/order" \
      -H "Content-Type: application/json" \
      -d "{\"customerId\":\"$CUST_ID\",\"items\":[{\"sku\":\"ITEM-A\",\"quantity\":2,\"price\":49.99}],\"shippingAddress\":\"Test Address\"}")

    echo -e "${BLUE}Response:${NC}"
    echo "$RESPONSE" | python -m json.tool 2>/dev/null || echo "$RESPONSE"
    echo -e "${GREEN}✓ Order sent${NC}"
  else
    echo "API not found"
  fi
}

clear_all_data() {
  echo -e "\n${RED}⚠️  WARNING: This will delete all data${NC}"
  echo -n "Are you sure? (yes/no): "
  read CONFIRM
  if [ "$CONFIRM" = "yes" ]; then
    echo "Clearing DynamoDB..."
    aws dynamodb delete-table --table-name Orders 2>/dev/null || true
    sleep 1
    aws dynamodb create-table --table-name Orders --attribute-definitions AttributeName=orderId,AttributeType=S --key-schema AttributeName=orderId,KeyType=HASH --billing-mode PAY_PER_REQUEST

    echo "Clearing S3..."
    aws s3 rm s3://order-receipts --recursive

    echo "Clearing SQS..."
    QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text 2>/dev/null)
    if [ ! -z "$QUEUE_URL" ]; then
      aws sqs purge-queue --queue-url "$QUEUE_URL"
    fi

    echo -e "${GREEN}✓ All data cleared${NC}"
  else
    echo "Cancelled"
  fi
}

show_summary() {
  echo -e "\n${BLUE}=========================================${NC}"
  echo -e "${GREEN}           PIPELINE SUMMARY${NC}"
  echo -e "${BLUE}=========================================${NC}"

  echo -e "\n${YELLOW}DynamoDB:${NC}"
  COUNT=$(aws dynamodb scan --table-name Orders --select COUNT --query 'Count' --output text)
  echo -e "  Orders: ${GREEN}$COUNT${NC}"

  echo -e "\n${YELLOW}S3:${NC}"
  RECEIPTS=$(aws s3 ls s3://order-receipts --recursive | wc -l)
  echo -e "  Receipts: ${GREEN}$RECEIPTS${NC}"

  echo -e "\n${YELLOW}SQS:${NC}"
  QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text 2>/dev/null)
  if [ ! -z "$QUEUE_URL" ]; then
    MSG_COUNT=$(aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names ApproximateNumberOfMessages --query 'Attributes.ApproximateNumberOfMessages' --output text)
    echo -e "  Messages in Queue: ${GREEN}$MSG_COUNT${NC}"
  fi

  echo -e "\n${YELLOW}SNS:${NC}"
  TOPIC_ARN=$(aws sns list-topics --query 'Topics[?contains(TopicArn, `order-events`)].TopicArn' --output text 2>/dev/null)
  if [ ! -z "$TOPIC_ARN" ]; then
    SUBS=$(aws sns list-subscriptions-by-topic --topic-arn "$TOPIC_ARN" --query 'length(Subscriptions)' --output text)
    echo -e "  Email Subscriptions: ${GREEN}$SUBS${NC}"
  fi

  echo -e "\n${YELLOW}API Gateway:${NC}"
  API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text 2>/dev/null)
  if [ ! -z "$API_ID" ]; then
    echo -e "  API ID: ${GREEN}$API_ID${NC}"
  fi

  echo -e "\n${BLUE}=========================================${NC}\n"
}

# Main Loop
while true; do
  show_menu
  read CHOICE

  case $CHOICE in
    1) dynamodb_count ;;
    2) dynamodb_list ;;
    3) dynamodb_latest ;;
    4) dynamodb_specific ;;
    5) s3_list ;;
    6) s3_latest ;;
    7) s3_size ;;
    8) sqs_status ;;
    9) sqs_messages ;;
    10) sqs_purge ;;
    11) sns_details ;;
    12) sns_subscriptions ;;
    13) sns_test ;;
    14) kinesis_status ;;
    15) kinesis_events ;;
    16) lambda_list ;;
    17) lambda_config ;;
    18) lambda_logs ;;
    19) api_details ;;
    20) api_test ;;
    21) show_summary ;;
    22) send_test_order ;;
    23) clear_all_data ;;
    0) echo "Exiting..."; exit 0 ;;
    *) echo -e "${RED}Invalid option${NC}" ;;
  esac

  echo ""
  echo -n "Press Enter to continue..."
  read
done
