#!/bin/bash
set -e

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "=================================================="
echo "Starting Order Processing Services"
echo "=================================================="

# Install dependencies
echo ""
echo "Installing dependencies..."
pip install -r services/requirements.txt -q

# Start order processor (HTTP server)
echo ""
echo "Starting Order Processor Service (port 5001)..."
python services/order_processor.py &
PROCESSOR_PID=$!

# Start order fulfillment worker
echo "Starting Order Fulfillment Worker..."
python services/order_fulfillment.py &
WORKER_PID=$!

# Wait a bit for services to start
sleep 2

# Update API Gateway to point to HTTP service instead of Lambda
echo ""
echo "=================================================="
echo "Services Started!"
echo "=================================================="
echo ""
echo "Order Processor: http://localhost:5001/order"
echo "Health Check: http://localhost:5001/health"
echo ""
echo "Test the API:"
echo "  curl -X POST http://localhost:5001/order \\"
echo "    -H 'Content-Type: application/json' \\"
echo "    -d '{\"customerId\":\"CUST-001\",\"items\":[{\"sku\":\"TEST\",\"quantity\":1,\"price\":99.99}],\"shippingAddress\":\"Test\"}'"
echo ""
echo "Press Ctrl+C to stop both services"
echo ""

# Wait for both processes
wait $PROCESSOR_PID $WORKER_PID
