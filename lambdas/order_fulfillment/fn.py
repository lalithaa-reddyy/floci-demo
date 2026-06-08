import json
import boto3
import os
from datetime import datetime

def get_clients():
    """Initialize AWS clients"""
    endpoint = os.environ.get('AWS_ENDPOINT_URL', None)
    dynamodb = boto3.resource('dynamodb', endpoint_url=endpoint)
    s3 = boto3.client('s3', endpoint_url=endpoint)
    sns = boto3.client('sns', endpoint_url=endpoint)
    kinesis = boto3.client('kinesis', endpoint_url=endpoint)
    return dynamodb, s3, sns, kinesis

def handler(event, context):
    """SQS → Lambda: order-fulfillment"""
    print(f"Received {len(event['Records'])} messages")

    batch_item_failures = []
    dynamodb, s3, sns, kinesis = get_clients()
    
    table_name = os.environ.get('TABLE_NAME', 'Orders')
    bucket_name = os.environ.get('BUCKET_NAME', 'order-receipts')
    topic_arn = os.environ.get('TOPIC_ARN', '')
    stream_name = os.environ.get('STREAM_NAME', 'order-stream')
    
    table = dynamodb.Table(table_name)

    for record in event['Records']:
        message_id = record['messageId']
        try:
            order_data = json.loads(record['body'])
            order_id = order_data['orderId']
            print(f"Processing {order_id}...")

            # Store in DynamoDB
            timestamp = datetime.utcnow().isoformat()
            total_amount = order_data['totalAmount']
            discount = order_data.get('discount', 0)
            tax = order_data.get('tax', 0)
            net_revenue = total_amount - discount

            item = {
                'orderId': order_data['orderId'],
                'customerId': order_data['customerId'],
                'totalAmount': total_amount,
                'revenue': total_amount,
                'discount': discount,
                'tax': tax,
                'netRevenue': net_revenue,
                'shippingAddress': order_data['shippingAddress'],
                'status': 'FULFILLED',
                'itemCount': len(order_data['items']),
                'items': json.dumps(order_data['items']),
                'fulfilledAt': timestamp
            }
            table.put_item(Item=item)
            print(f"  - Stored in DynamoDB")

            # Upload to S3
            receipt = {
                'orderId': order_data['orderId'],
                'customerId': order_data['customerId'],
                'items': order_data['items'],
                'totalAmount': order_data['totalAmount'],
                'shippingAddress': order_data['shippingAddress'],
                'status': 'FULFILLED',
                'generatedAt': timestamp
            }
            s3.put_object(Bucket=bucket_name, Key=f"{order_id}.json", Body=json.dumps(receipt), ContentType='application/json')
            print(f"  - Uploaded to S3")

            # Publish to SNS if topic exists
            if topic_arn:
                message = {
                    'eventType': 'ORDER_FULFILLED',
                    'orderId': order_id,
                    'customerId': order_data['customerId'],
                    'totalAmount': order_data['totalAmount'],
                    'itemCount': len(order_data['items']),
                    'timestamp': timestamp
                }
                sns.publish(TopicArn=topic_arn, Subject='Order Fulfilled', Message=json.dumps(message))
                print(f"  - Published to SNS")

            # Record in Kinesis
            kinesis_event = {
                'eventType': 'ORDER_FULFILLED',
                'orderId': order_id,
                'customerId': order_data['customerId'],
                'totalAmount': order_data['totalAmount'],
                'itemCount': len(order_data['items']),
                'timestamp': timestamp
            }
            kinesis.put_record(StreamName=stream_name, Data=json.dumps(kinesis_event), PartitionKey=order_id)
            print(f"  - Recorded in Kinesis")

            print(f"✓ {order_id} processed")

        except Exception as e:
            print(f"ERROR: {str(e)}")
            import traceback
            traceback.print_exc()
            batch_item_failures.append({'itemId': message_id})

    return {'batchItemFailures': batch_item_failures}
