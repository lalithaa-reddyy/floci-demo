#!/bin/bash
# Order Fulfillment Worker - processes orders from SQS

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "Order Fulfillment Worker Started"
echo "Watching SQS queue for orders..."
echo ""
echo "Press Ctrl+C to stop"
echo ""

while true; do
    python << 'PYWORKER'
import boto3
import json
import time
from datetime import datetime
from decimal import Decimal

# Initialize clients
sqs = boto3.client('sqs', endpoint_url='http://localhost:4566', region_name='us-east-1')
dynamodb = boto3.resource('dynamodb', endpoint_url='http://localhost:4566', region_name='us-east-1')
s3 = boto3.client('s3', endpoint_url='http://localhost:4566', region_name='us-east-1')
kinesis = boto3.client('kinesis', endpoint_url='http://localhost:4566', region_name='us-east-1')

# Get queue
try:
    queues = sqs.list_queues()['QueueUrls']
    queue = [q for q in queues if 'orders-queue' in q][0]
except:
    print("No queues found")
    exit(0)

# Poll for messages
resp = sqs.receive_message(QueueUrl=queue, MaxNumberOfMessages=1, WaitTimeSeconds=5)

if 'Messages' not in resp:
    print(".", end="", flush=True)
    exit(0)

msg = resp['Messages'][0]
body = msg['Body'].strip()

if not body:
    sqs.delete_message(QueueUrl=queue, ReceiptHandle=msg['ReceiptHandle'])
    print("x", end="", flush=True)
    exit(0)

try:
    order = json.loads(body)
    order_id = order['orderId']
    ts = datetime.utcnow().isoformat()
    
    print(f"\nProcessing order {order_id[:8]}...", flush=True)
    
    # DynamoDB
    dynamodb.Table('Orders').put_item(Item={
        'orderId': order_id,
        'customerId': order['customerId'],
        'totalAmount': Decimal(str(order['totalAmount'])),
        'shippingAddress': order['shippingAddress'],
        'status': 'FULFILLED',
        'itemCount': len(order['items']),
        'items': json.dumps(order['items']),
        'fulfilledAt': ts
    })
    print("  - DynamoDB: OK", flush=True)
    
    # S3
    s3.put_object(
        Bucket='order-receipts',
        Key=f"{order_id}.json",
        Body=json.dumps(order),
        ContentType='application/json'
    )
    print("  - S3: OK", flush=True)
    
    # Kinesis
    kinesis.put_record(
        StreamName='order-stream',
        Data=json.dumps({
            'eventType': 'ORDER_FULFILLED',
            'orderId': order_id,
            'customerId': order['customerId'],
            'totalAmount': order['totalAmount'],
            'timestamp': ts
        }),
        PartitionKey=order_id
    )
    print("  - Kinesis: OK", flush=True)
    
    # SQS
    sqs.delete_message(QueueUrl=queue, ReceiptHandle=msg['ReceiptHandle'])
    print("  - SQS: Deleted", flush=True)
    print(f"✓ Order {order_id[:8]}... fulfilled!", flush=True)
    
except Exception as e:
    print(f"Error: {e}", flush=True)
    sqs.delete_message(QueueUrl=queue, ReceiptHandle=msg['ReceiptHandle'])

PYWORKER

    sleep 1
done
