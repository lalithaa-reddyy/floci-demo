"""
Order Fulfillment Worker - Replaces Lambda: order-fulfillment
Polls SQS and processes orders, stores in DynamoDB, S3, SNS, Kinesis
"""

import boto3
import json
import time
import os
from datetime import datetime

# AWS Configuration
AWS_ENDPOINT = os.environ.get('AWS_ENDPOINT_URL', 'http://localhost:4566')

sqs = boto3.client('sqs', endpoint_url=AWS_ENDPOINT, region_name='us-east-1')
dynamodb = boto3.resource('dynamodb', endpoint_url=AWS_ENDPOINT, region_name='us-east-1')
s3 = boto3.client('s3', endpoint_url=AWS_ENDPOINT, region_name='us-east-1')
sns = boto3.client('sns', endpoint_url=AWS_ENDPOINT, region_name='us-east-1')
kinesis = boto3.client('kinesis', endpoint_url=AWS_ENDPOINT, region_name='us-east-1')

QUEUE_URL = 'http://localhost:4566/000000000000/us-east-1/orders-queue'
TABLE_NAME = 'Orders'
BUCKET_NAME = 'order-receipts'
STREAM_NAME = 'order-stream'

def get_topic_arn():
    """Get SNS topic ARN"""
    try:
        response = sns.list_topics()
        topics = response.get('Topics', [])
        for topic in topics:
            if 'order-events' in topic['TopicArn']:
                return topic['TopicArn']
    except:
        pass
    return None

def process_message(order_data, message_id):
    """Process a single order message"""
    try:
        order_id = order_data['orderId']
        print(f"\nProcessing order {order_id}...")
        
        # Store in DynamoDB
        table = dynamodb.Table(TABLE_NAME)
        timestamp = datetime.utcnow().isoformat()
        
        item = {
            'orderId': order_data['orderId'],
            'customerId': order_data['customerId'],
            'totalAmount': order_data['totalAmount'],
            'shippingAddress': order_data['shippingAddress'],
            'status': 'FULFILLED',
            'itemCount': len(order_data['items']),
            'items': json.dumps(order_data['items']),
            'fulfilledAt': timestamp
        }
        table.put_item(Item=item)
        print(f"  ✓ Stored in DynamoDB")
        
        # Upload receipt to S3
        receipt = {
            'orderId': order_data['orderId'],
            'customerId': order_data['customerId'],
            'items': order_data['items'],
            'totalAmount': order_data['totalAmount'],
            'shippingAddress': order_data['shippingAddress'],
            'status': 'FULFILLED',
            'generatedAt': timestamp
        }
        s3.put_object(
            Bucket=BUCKET_NAME,
            Key=f"{order_id}.json",
            Body=json.dumps(receipt, indent=2),
            ContentType='application/json'
        )
        print(f"  ✓ Uploaded receipt to S3")
        
        # Publish to SNS if topic exists
        topic_arn = get_topic_arn()
        if topic_arn:
            message = {
                'eventType': 'ORDER_FULFILLED',
                'orderId': order_id,
                'customerId': order_data['customerId'],
                'totalAmount': order_data['totalAmount'],
                'itemCount': len(order_data['items']),
                'timestamp': timestamp
            }
            sns.publish(
                TopicArn=topic_arn,
                Subject='Order Fulfilled',
                Message=json.dumps(message, indent=2)
            )
            print(f"  ✓ Published to SNS")
        
        # Record in Kinesis
        kinesis_event = {
            'eventType': 'ORDER_FULFILLED',
            'orderId': order_id,
            'customerId': order_data['customerId'],
            'totalAmount': order_data['totalAmount'],
            'itemCount': len(order_data['items']),
            'timestamp': timestamp
        }
        kinesis.put_record(
            StreamName=STREAM_NAME,
            Data=json.dumps(kinesis_event),
            PartitionKey=order_id
        )
        print(f"  ✓ Recorded in Kinesis")
        
        # Delete from SQS
        sqs.delete_message(QueueUrl=QUEUE_URL, ReceiptHandle=message_id)
        print(f"  ✓ Removed from SQS")
        print(f"✓ Order {order_id} fulfilled")
        
        return True
    
    except Exception as e:
        print(f"  ✗ Error: {str(e)}")
        import traceback
        traceback.print_exc()
        return False

def poll_queue():
    """Poll SQS queue for messages"""
    print("Starting Order Fulfillment Worker...")
    print(f"Polling queue: {QUEUE_URL}")
    
    while True:
        try:
            # Get messages
            response = sqs.receive_message(
                QueueUrl=QUEUE_URL,
                MaxNumberOfMessages=10,
                WaitTimeSeconds=5
            )
            
            messages = response.get('Messages', [])
            if messages:
                print(f"\n[{datetime.utcnow().isoformat()}] Received {len(messages)} messages")
                
                for message in messages:
                    try:
                        order_data = json.loads(message['Body'])
                        process_message(order_data, message['ReceiptHandle'])
                    except json.JSONDecodeError as e:
                        print(f"  ✗ Invalid JSON: {str(e)}")
                        sqs.delete_message(QueueUrl=QUEUE_URL, ReceiptHandle=message['ReceiptHandle'])
            else:
                print(f"[{datetime.utcnow().isoformat()}] No messages, waiting...")
        
        except Exception as e:
            print(f"Error polling queue: {str(e)}")
            import traceback
            traceback.print_exc()
            time.sleep(5)

if __name__ == '__main__':
    poll_queue()
