#!/bin/bash

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "=========================================="
echo "FLOCI PIPELINE - BULK ORDER DEMO"
echo "=========================================="
echo ""

# Function to submit order
submit_order() {
    local customer=$1
    local sku=$2
    local qty=$3
    local price=$4
    local address=$5

    echo -n "Submitting order for $customer... "

    RESPONSE=$(curl -s -X POST http://localhost:5001/order \
      -H 'Content-Type: application/json' \
      -d "{
        \"customerId\": \"$customer\",
        \"items\": [{\"sku\": \"$sku\", \"quantity\": $qty, \"price\": $price}],
        \"shippingAddress\": \"$address\"
      }")

    ORDER_ID=$(echo "$RESPONSE" | python -c "import sys, json; print(json.load(sys.stdin)['orderId'])" 2>/dev/null)

    if [ -z "$ORDER_ID" ]; then
        echo "FAILED"
        return 1
    fi

    echo "OK (Order: ${ORDER_ID:0:8}...)"
}

# Submit bulk orders
echo "Step 1: Submitting bulk orders..."
echo ""

submit_order "CUST-101" "LAPTOP" 1 1299.99 "123 Main St, Hyderabad"
submit_order "CUST-102" "MONITOR" 2 399.99 "456 Park Ave, Mumbai"
submit_order "CUST-103" "KEYBOARD" 3 89.99 "789 Broadway, Delhi"
submit_order "CUST-104" "MOUSE" 5 49.99 "321 Oak Rd, Bangalore"
submit_order "CUST-105" "HEADPHONES" 2 199.99 "654 Pine St, Pune"
submit_order "CUST-106" "WEBCAM" 1 129.99 "987 Elm Way, Chennai"
submit_order "CUST-107" "USB-HUB" 4 59.99 "246 Cedar Ln, Kolkata"
submit_order "CUST-108" "DESK-LAMP" 2 79.99 "135 Birch Ct, Ahmedabad"
submit_order "CUST-109" "PHONE-STAND" 3 29.99 "802 Maple Dr, Jaipur"
submit_order "CUST-110" "LAPTOP-BAG" 1 149.99 "579 Spruce Pl, Lucknow"

echo ""
echo "Step 2: Waiting for processing (5 seconds)..."
sleep 5

# Check results
echo ""
echo "Step 3: Processing summary..."
echo ""

python << 'PYTEST'
import boto3
import json
from decimal import Decimal
from datetime import datetime

endpoint = 'http://localhost:4566'

print("="*50)
print("RESULTS SUMMARY")
print("="*50)
print("")

# DynamoDB
try:
    dynamodb = boto3.resource('dynamodb', endpoint_url=endpoint, region_name='us-east-1')
    orders = dynamodb.Table('Orders').scan()

    total_revenue = 0
    print(f"📊 DynamoDB Orders: {orders['Count']} total")
    print("-" * 50)

    for item in sorted(orders['Items'], key=lambda x: x['orderId']):
        total = float(item.get('totalAmount', 0))
        total_revenue += total
        items_count = item.get('itemCount', 0)
        print(f"  {item['orderId'][:12]} | {item['customerId']:10} | ${total:8.2f} | {items_count} items")

    print("-" * 50)
    print(f"  Total Revenue: ${total_revenue:,.2f}")
    print("")
except Exception as e:
    print(f"❌ DynamoDB Error: {e}")
    print("")

# S3
try:
    s3 = boto3.client('s3', endpoint_url=endpoint, region_name='us-east-1')
    objects = s3.list_objects_v2(Bucket='order-receipts')
    count = objects.get('KeyCount', 0)

    print(f"📁 S3 Receipts: {count} files")
    print("-" * 50)
    for obj in sorted(objects.get('Contents', []), key=lambda x: x['Key']):
        print(f"  {obj['Key']}")
    print("")
except Exception as e:
    print(f"❌ S3 Error: {e}")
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

    print(f"📡 Kinesis Events: {count} recorded")
    print("-" * 50)
    for record in records['Records']:
        data = json.loads(record['Data'])
        print(f"  {data['eventType']:20} | {data['orderId'][:12]} | ${data['totalAmount']:8.2f}")
    print("")
except Exception as e:
    print(f"❌ Kinesis Error: {e}")
    print("")

print("="*50)
print("✓ BULK ORDER DEMO COMPLETE!")
print("="*50)
PYTEST
