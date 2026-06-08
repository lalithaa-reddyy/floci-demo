import json
import boto3
import os

def handler(event, context):
    try:
        print(f"Event: {json.dumps(event)}")
        body = event.get('body', '{}')
        if isinstance(body, str):
            data = json.loads(body)
        else:
            data = body

        # Put order into SQS queue
        endpoint = os.environ.get('AWS_ENDPOINT_URL', None)
        sqs = boto3.client('sqs', endpoint_url=endpoint)
        queue_url = os.environ.get('QUEUE_URL', 'http://localhost:4566/000000000000/us-east-1/orders-queue')

        sqs.send_message(
            QueueUrl=queue_url,
            MessageBody=json.dumps(data)
        )
        print(f"Order {data.get('orderId')} sent to queue")

        return {
            'statusCode': 202,
            'body': json.dumps({'message': 'Order received and queued', 'orderId': data.get('orderId')}),
            'headers': {'Content-Type': 'application/json'}
        }
    except Exception as e:
        print(f"ERROR: {str(e)}")
        import traceback
        traceback.print_exc()
        return {
            'statusCode': 500,
            'body': json.dumps({'error': str(e)}),
            'headers': {'Content-Type': 'application/json'}
        }
