from flask import Flask, request, jsonify
import boto3
import uuid
import json
from datetime import datetime

app = Flask(__name__)
sqs = boto3.client('sqs', endpoint_url='http://localhost:4566', region_name='us-east-1')
kinesis = boto3.client('kinesis', endpoint_url='http://localhost:4566', region_name='us-east-1')

@app.route('/order', methods=['POST'])
def handle():
    try:
        data = request.get_json()
        
        # Validate
        for f in ['customerId', 'items', 'shippingAddress']:
            if f not in data:
                return {'error': f'Missing {f}'}, 400
        
        # Generate order
        order_id = str(uuid.uuid4())
        ts = datetime.utcnow().isoformat()
        items = data['items']
        total = sum(item.get('quantity', 0) * item.get('price', 0) for item in items)
        
        # SQS message
        msg = {
            'orderId': order_id,
            'customerId': data['customerId'],
            'items': items,
            'totalAmount': total,
            'shippingAddress': data['shippingAddress'],
            'status': 'RECEIVED',
            'timestamp': ts
        }
        
        # Send to SQS
        queues = sqs.list_queues()['QueueUrls']
        q = [x for x in queues if 'orders-queue' in x][0]
        sqs.send_message(QueueUrl=q, MessageBody=json.dumps(msg))
        
        # Send to Kinesis
        kinesis.put_record(
            StreamName='order-stream',
            Data=json.dumps({'eventType': 'ORDER_RECEIVED', 'orderId': order_id, 'customerId': data['customerId'], 'timestamp': ts}),
            PartitionKey=order_id
        )
        
        return jsonify({'orderId': order_id, 'status': 'received', 'message': 'Order queued'}), 200
    
    except Exception as e:
        return jsonify({'error': str(e)}), 500

@app.route('/health', methods=['GET'])
def health():
    return jsonify({'status': 'ok'}), 200

if __name__ == '__main__':
    app.run(port=5001, debug=False, use_reloader=False)
