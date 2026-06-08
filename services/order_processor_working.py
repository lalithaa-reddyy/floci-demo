from flask import Flask, request, jsonify
import boto3

app = Flask(__name__)
sqs = boto3.client('sqs', endpoint_url='http://localhost:4566', region_name='us-east-1')

@app.route('/order', methods=['POST'])
def handle():
    with open(r'c:\Users\lreddy1\floci-order-pipeline\services\debug.log', 'a') as f:
        f.write("HANDLER CALLED\n")
    
    try:
        data = request.get_json()
        with open(r'c:\Users\lreddy1\floci-order-pipeline\services\debug.log', 'a') as f:
            f.write(f"Got data: {data}\n")
        
        queues = sqs.list_queues()['QueueUrls']
        with open(r'c:\Users\lreddy1\floci-order-pipeline\services\debug.log', 'a') as f:
            f.write(f"Queues: {queues}\n")
        
        queue = [q for q in queues if 'orders' in q][0]
        with open(r'c:\Users\lreddy1\floci-order-pipeline\services\debug.log', 'a') as f:
            f.write(f"Sending to: {queue}\n")
        
        sqs.send_message(QueueUrl=queue, MessageBody='test')
        with open(r'c:\Users\lreddy1\floci-order-pipeline\services\debug.log', 'a') as f:
            f.write("SUCCESS\n")
        return {'status': 'ok'}, 200
    except Exception as e:
        with open(r'c:\Users\lreddy1\floci-order-pipeline\services\debug.log', 'a') as f:
            f.write(f"ERROR: {e}\n")
        return {'error': str(e)}, 500

if __name__ == '__main__':
    app.run(port=5001, debug=False, use_reloader=False)
