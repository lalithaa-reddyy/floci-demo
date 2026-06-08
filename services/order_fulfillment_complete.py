"""
Order Fulfillment Worker - Uses ALL 7 Services
Demonstrates: SQS, SNS, Kinesis, DynamoDB, S3 (+ API Gateway, Lambda replaced)
"""

import boto3
import json
import time
from datetime import datetime
from decimal import Decimal

# Initialize all AWS clients
sqs = boto3.client('sqs', endpoint_url='http://localhost:4566', region_name='us-east-1')
sns = boto3.client('sns', endpoint_url='http://localhost:4566', region_name='us-east-1')
dynamodb = boto3.resource('dynamodb', endpoint_url='http://localhost:4566', region_name='us-east-1')
s3 = boto3.client('s3', endpoint_url='http://localhost:4566', region_name='us-east-1')
kinesis = boto3.client('kinesis', endpoint_url='http://localhost:4566', region_name='us-east-1')

def get_sns_topic_arn():
    """Get the SNS topic ARN for order events"""
    try:
        response = sns.list_topics()
        for topic in response.get('Topics', []):
            if 'order-events' in topic['TopicArn']:
                return topic['TopicArn']
    except:
        pass
    return None

def process_order(order_data, receipt_handle, queue_url):
    """Process a single order using all services"""
    
    order_id = order_data['orderId']
    customer_id = order_data['customerId']
    timestamp = datetime.utcnow().isoformat()
    total_amount = order_data['totalAmount']
    
    print(f"\n{'='*60}")
    print(f"Processing Order: {order_id}")
    print(f"Customer: {customer_id}")
    print(f"Total: ${total_amount}")
    print(f"{'='*60}\n")
    
    try:
        # 1. DYNAMODB - Store order
        print("1. DynamoDB: Storing order...")
        table = dynamodb.Table('Orders')
        table.put_item(Item={
            'orderId': order_id,
            'customerId': customer_id,
            'totalAmount': Decimal(str(total_amount)),
            'shippingAddress': order_data['shippingAddress'],
            'status': 'FULFILLED',
            'itemCount': len(order_data['items']),
            'items': json.dumps(order_data['items']),
            'fulfilledAt': timestamp
        })
        print("   ✓ Order stored in DynamoDB\n")
        
        # 2. S3 - Upload receipt
        print("2. S3: Uploading receipt...")
        receipt = {
            'orderId': order_id,
            'customerId': customer_id,
            'items': order_data['items'],
            'totalAmount': total_amount,
            'shippingAddress': order_data['shippingAddress'],
            'status': 'FULFILLED',
            'generatedAt': timestamp
        }
        s3.put_object(
            Bucket='order-receipts',
            Key=f"{order_id}.json",
            Body=json.dumps(receipt, indent=2),
            ContentType='application/json'
        )
        print("   ✓ Receipt uploaded to S3\n")
        
        # 3. SNS - Publish notification
        print("3. SNS: Publishing notification...")
        topic_arn = get_sns_topic_arn()
        if topic_arn:
            notification = {
                'eventType': 'ORDER_FULFILLED',
                'orderId': order_id,
                'customerId': customer_id,
                'totalAmount': total_amount,
                'itemCount': len(order_data['items']),
                'timestamp': timestamp,
                'receiptUrl': f"s3://order-receipts/{order_id}.json"
            }
            sns.publish(
                TopicArn=topic_arn,
                Subject=f'Order Fulfilled: {order_id[:8]}...',
                Message=json.dumps(notification, indent=2)
            )
            print("   ✓ Notification published to SNS\n")
        else:
            print("   ⚠ SNS topic not found (no notification sent)\n")
        
        # 4. KINESIS - Record audit trail
        print("4. Kinesis: Recording audit trail...")
        kinesis_event = {
            'eventType': 'ORDER_FULFILLED',
            'orderId': order_id,
            'customerId': customer_id,
            'totalAmount': total_amount,
            'itemCount': len(order_data['items']),
            'timestamp': timestamp,
            'service': 'order-fulfillment'
        }
        kinesis.put_record(
            StreamName='order-stream',
            Data=json.dumps(kinesis_event),
            PartitionKey=order_id
        )
        print("   ✓ Event recorded in Kinesis\n")
        
        # 5. SQS - Delete processed message
        print("5. SQS: Deleting from queue...")
        sqs.delete_message(QueueUrl=queue_url, ReceiptHandle=receipt_handle)
        print("   ✓ Message removed from SQS\n")
        
        print(f"{'='*60}")
        print(f"✓ Order {order_id} FULFILLED")
        print(f"{'='*60}\n")
        
        return True
        
    except Exception as e:
        print(f"   ✗ ERROR: {str(e)}\n")
        return False

def main():
    """Poll SQS and process orders continuously"""
    
    print("\n" + "="*60)
    print("ORDER FULFILLMENT WORKER")
    print("="*60)
    print("\nServices in use:")
    print("  1. SQS      - Message queue")
    print("  2. SNS      - Event notifications")
    print("  3. Kinesis  - Audit trail")
    print("  4. DynamoDB - Order storage")
    print("  5. S3       - Receipt storage")
    print("\nListening for orders...")
    print("Press Ctrl+C to stop\n")
    
    # Get SQS queue
    queues = sqs.list_queues()['QueueUrls']
    queue_url = [q for q in queues if 'orders-queue' in q][0]
    
    attempts = 0
    
    while True:
        try:
            attempts += 1
            
            # Poll for messages
            response = sqs.receive_message(
                QueueUrl=queue_url,
                MaxNumberOfMessages=1,
                WaitTimeSeconds=5
            )
            
            if 'Messages' not in response:
                print(".", end="", flush=True)
                continue
            
            msg = response['Messages'][0]
            body = msg['Body'].strip()
            
            if not body:
                # Skip empty messages
                sqs.delete_message(QueueUrl=queue_url, ReceiptHandle=msg['ReceiptHandle'])
                continue
            
            try:
                order = json.loads(body)
                success = process_order(order, msg['ReceiptHandle'], queue_url)
                
                if not success:
                    # Keep message in queue for retry
                    pass
                    
            except json.JSONDecodeError:
                # Invalid JSON, skip
                sqs.delete_message(QueueUrl=queue_url, ReceiptHandle=msg['ReceiptHandle'])
            
        except KeyboardInterrupt:
            print("\n\nShutting down...")
            break
        except Exception as e:
            print(f"\nError: {e}")
            time.sleep(1)

if __name__ == '__main__':
    main()
