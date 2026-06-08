#!/bin/bash

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "=========================================="
echo "FLOCI PIPELINE - TEST DEMO"
echo "=========================================="
echo ""

# Function to submit order
submit_order() {
    local customer=$1
    local sku=$2
    local qty=$3
    local price=$4
    
    echo "Submitting order for $customer..."
    
    RESPONSE=$(curl -s -X POST http://localhost:5001/order \
      -H 'Content-Type: application/json' \
      -d "{
        \"customerId\": \"$customer\",
        \"items\": [{\"sku\": \"$sku\", \"quantity\": $qty, \"price\": $price}],
        \"shippingAddress\": \"123 Main St, Hyderabad\"
      }")
    
    ORDER_ID=$(echo "$RESPONSE" | python -c "import sys, json; print(json.load(sys.stdin)['orderId'])" 2>/dev/null)
    
    if [ -z "$ORDER_ID" ]; then
        echo "ERROR: Failed to submit order"
        return 1
    fi
    
    echo "  Order ID: $ORDER_ID"
    echo "  Status: RECEIVED"
    echo ""
}

# Submit test orders
echo "Step 1: Submitting test orders..."
echo ""

submit_order "CUST-001" "LAPTOP" 1 999.99
submit_order "CUST-002" "PHONE" 2 499.99
submit_order "CUST-003" "TABLET" 1 299.99

sleep 2

# Check results
echo "Step 2: Processing orders..."
echo ""

python << 'PYTEST'
import boto3
import json
from decimal import Decimal

endpoint = 'http://localhost:4566'

print("Querying results...")
print("")

# DynamoDB
try:
    dynamodb = boto3.resource('dynamodb', endpoint_url=endpoint, region_name='us-east-1')
    orders = dynamodb.Table('Orders').scan()
    
    print(f"DynamoDB Orders: {orders['Count']}")
    for item in orders['Items']:
        total = float(item.get('totalAmount', 0))
        print(f"  - {item['orderId'][:8]}... | Customer: {item['customerId']} | Total: ${total:.2f}")
except Exception as e:
    print(f"DynamoDB Error: {e}")

print("")

# S3
try:
    s3 = boto3.client('s3', endpoint_url=endpoint, region_name='us-east-1')
    objects = s3.list_objects_v2(Bucket='order-receipts')
    count = objects.get('KeyCount', 0)
    
    print(f"S3 Receipts: {count}")
    for obj in objects.get('Contents', []):
        print(f"  - {obj['Key']}")
except Exception as e:
    print(f"S3 Error: {e}")

print("")

# Kinesis
try:
    kinesis = boto3.client('kinesis', endpoint_url=endpoint, region_name='us-east-1')
    stream = kinesis.describe_stream(StreamName='order-stream')
    shard_id = stream['StreamDescription']['Shards'][0]['ShardId']
    iterator = kinesis.get_shard_iterator(
        StreamName='order-stream',
        ShardId=shard_id,
        ShardIteratorType='TRIM_HORIZON'
    )['ShardIterator']
    
    records = kinesis.get_records(ShardIterator=iterator)
    count = len(records['Records'])
    
    print(f"Kinesis Events: {count}")
    for record in records['Records'][-4:]:
        data = json.loads(record['Data'])
        print(f"  - {data['eventType']}: {data['orderId'][:8]}...")
except Exception as e:
    print(f"Kinesis Error: {e}")

print("")
print("========================================")
print("TEST COMPLETE!")
print("========================================")
PYTEST
