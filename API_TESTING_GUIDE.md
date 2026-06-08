# API Endpoint Testing Guide

## Prerequisites

Before testing the API, ensure:
1. Docker is installed and in your PATH
2. Floci container is running
3. AWS resources are initialized
4. Lambda functions are deployed

---

## Step 1: Start Services

### Option A: Using Command Line (Git Bash or PowerShell)
```bash
docker compose up -d
```

### Option B: Using Docker Desktop
1. Open Docker Desktop
2. Run in Terminal:
   ```bash
   docker compose up -d
   ```

### Option C: Using start.sh Script
```bash
bash start.sh
```

---

## Step 2: Initialize and Deploy

After container is running, run in sequence:

```bash
# 1. Initialize AWS resources
bash init-scripts/01-setup.sh

# 2. Deploy Lambda functions
bash deploy.sh

# 3. Run tests to verify
bash test_pipeline.sh
```

---

## Step 3: Get API Endpoint

After deployment, the API endpoint will be:

```
http://localhost:4566/restapis/[API_ID]/dev/_user_request_/order
```

To get the API_ID:
```bash
export AWS_ENDPOINT_URL=http://localhost:4566
aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text
```

---

## API Endpoint Details

### URL
```
POST http://localhost:4566/restapis/{API_ID}/dev/_user_request_/order
```

### Headers
```
Content-Type: application/json
```

### Request Body Schema
```json
{
  "customerId": "string",
  "items": [
    {
      "sku": "string",
      "quantity": number,
      "price": number
    }
  ],
  "shippingAddress": "string"
}
```

### Response Schema
```json
{
  "statusCode": 200,
  "body": "{\"message\": \"Hello from Lambda\", \"received\": {...}}",
  "headers": {
    "Content-Type": "application/json"
  }
}
```

---

## Testing Methods

### Method 1: Using curl (Easiest)

#### Get API ID first:
```bash
export AWS_ENDPOINT_URL=http://localhost:4566
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
echo "API ID: $API_ID"
```

#### Send test order:
```bash
curl -X POST "http://localhost:4566/restapis/$API_ID/dev/_user_request_/order" \
  -H "Content-Type: application/json" \
  -d '{
    "customerId": "CUST-001",
    "items": [
      {
        "sku": "ITEM-A",
        "quantity": 2,
        "price": 49.99
      }
    ],
    "shippingAddress": "123 Main St, Hyderabad, India"
  }'
```

### Method 2: Using Python

```python
import requests
import json

api_id = "YOUR_API_ID"  # Replace with actual API ID
url = f"http://localhost:4566/restapis/{api_id}/dev/_user_request_/order"

payload = {
    "customerId": "CUST-001",
    "items": [
        {
            "sku": "ITEM-A",
            "quantity": 2,
            "price": 49.99
        }
    ],
    "shippingAddress": "123 Main St, Hyderabad, India"
}

headers = {
    "Content-Type": "application/json"
}

response = requests.post(url, json=payload, headers=headers)
print(f"Status Code: {response.status_code}")
print(f"Response: {json.dumps(response.json(), indent=2)}")
```

### Method 3: Using Postman

1. **Create Request:**
   - Method: `POST`
   - URL: `http://localhost:4566/restapis/{API_ID}/dev/_user_request_/order`

2. **Set Headers:**
   - Key: `Content-Type`
   - Value: `application/json`

3. **Set Body (raw JSON):**
   ```json
   {
     "customerId": "CUST-001",
     "items": [
       {
         "sku": "ITEM-A",
         "quantity": 2,
         "price": 49.99
       }
     ],
     "shippingAddress": "123 Main St, Hyderabad, India"
   }
   ```

4. **Click Send**

### Method 4: Using the Demo Script

```bash
bash demo-test.sh
```

---

## Test Cases

### Test 1: Valid Order
```json
{
  "customerId": "CUST-001",
  "items": [
    {
      "sku": "ITEM-A",
      "quantity": 1,
      "price": 99.99
    }
  ],
  "shippingAddress": "123 Main St, City, Country"
}
```

**Expected Response:** 200 OK with message

### Test 2: Multiple Items
```json
{
  "customerId": "CUST-002",
  "items": [
    {
      "sku": "ITEM-A",
      "quantity": 2,
      "price": 49.99
    },
    {
      "sku": "ITEM-B",
      "quantity": 1,
      "price": 29.99
    }
  ],
  "shippingAddress": "456 Oak Ave, City, Country"
}
```

**Expected Response:** 200 OK

### Test 3: Edge Case - Zero Quantity
```json
{
  "customerId": "CUST-003",
  "items": [
    {
      "sku": "ITEM-A",
      "quantity": 0,
      "price": 99.99
    }
  ],
  "shippingAddress": "789 Pine Rd, City, Country"
}
```

**Expected Response:** 200 OK (application processes, but would flag as invalid in real world)

### Test 4: Missing Field
```json
{
  "customerId": "CUST-004",
  "items": [
    {
      "sku": "ITEM-A",
      "quantity": 1
    }
  ],
  "shippingAddress": "321 Elm St, City, Country"
}
```

**Expected Response:** Depends on Lambda validation

---

## Monitoring API Calls

### View API Logs
```bash
aws logs tail /aws/lambda/order-processor --follow
```

### Monitor Lambda Execution
```bash
aws lambda invoke \
  --function-name order-processor \
  --payload '{"body":"{\"customerId\":\"TEST\",\"items\":[{\"sku\":\"TEST\",\"quantity\":1,\"price\":99.99}],\"shippingAddress\":\"Test\"}"}' \
  /tmp/response.json && cat /tmp/response.json
```

### Check API Gateway
```bash
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
aws apigatewayv2 get-api --api-id "$API_ID" --output json | python -m json.tool
```

---

## Troubleshooting API Issues

### Issue: Connection Refused
**Cause:** Container not running
**Solution:** 
```bash
docker compose up -d
sleep 5
```

### Issue: 404 Not Found
**Cause:** Wrong API ID or route
**Solution:**
```bash
# Verify API exists
aws apigatewayv2 get-apis --output table

# Verify route exists
AWS_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
aws apigatewayv2 get-routes --api-id "$API_ID" --output table
```

### Issue: 500 Internal Server Error
**Cause:** Lambda function error
**Solution:**
```bash
# Check logs
aws logs tail /aws/lambda/order-processor --follow

# Check function
aws lambda get-function-configuration --function-name order-processor --output json
```

### Issue: Timeout
**Cause:** Container not responding
**Solution:**
```bash
# Check container status
docker-compose ps

# Restart container
docker-compose restart
```

---

## Performance Testing

### Load Test with Apache Bench
```bash
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)

ab -n 100 -c 10 -p payload.json -T application/json \
  "http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
```

### Load Test with curl Loop
```bash
for i in {1..10}; do
  echo "Request $i"
  curl -X POST "http://localhost:4566/restapis/YOUR_API_ID/dev/_user_request_/order" \
    -H "Content-Type: application/json" \
    -d '{...}' \
    -w "\nStatus: %{http_code}\n"
  sleep 1
done
```

---

## Integration Testing

### Full Pipeline Test
```bash
# 1. Send order
API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
curl -X POST "http://localhost:4566/restapis/$API_ID/dev/_user_request_/order" \
  -H "Content-Type: application/json" \
  -d '{...}'

# 2. Wait for processing
sleep 2

# 3. Verify in DynamoDB
aws dynamodb scan --table-name Orders --output table

# 4. Verify in S3
aws s3 ls s3://order-receipts --recursive

# 5. Verify in SQS (if messages remain)
QUEUE_URL=$(aws sqs get-queue-url --queue-name orders-queue --query 'QueueUrl' --output text)
aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names ApproximateNumberOfMessages --output table

# 6. Check logs
aws logs tail /aws/lambda/order-processor --follow
aws logs tail /aws/lambda/order-fulfillment --follow
```

---

## Useful Scripts

### get-api-endpoint.sh
```bash
#!/bin/bash
export AWS_ENDPOINT_URL=http://localhost:4566
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)
echo "API Endpoint: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
```

### test-api.sh
```bash
#!/bin/bash
export AWS_ENDPOINT_URL=http://localhost:4566
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

API_ID=$(aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text)

echo "Testing API: http://localhost:4566/restapis/$API_ID/dev/_user_request_/order"
echo ""

curl -X POST "http://localhost:4566/restapis/$API_ID/dev/_user_request_/order" \
  -H "Content-Type: application/json" \
  -d '{
    "customerId": "TEST-'$(date +%s)'",
    "items": [{"sku": "ITEM-A", "quantity": 1, "price": 99.99}],
    "shippingAddress": "123 Main St, City"
  }' \
  -w "\n\nStatus Code: %{http_code}\n"
```

---

## Summary

| Task | Command |
|------|---------|
| Start container | `docker compose up -d` |
| Initialize | `bash init-scripts/01-setup.sh` |
| Deploy | `bash deploy.sh` |
| Get API ID | `aws apigatewayv2 get-apis --query 'Items[0].ApiId' --output text` |
| Test API | `bash demo-test.sh` or `curl ...` |
| View logs | `aws logs tail /aws/lambda/order-processor --follow` |
| Check DynamoDB | `aws dynamodb scan --table-name Orders --output table` |
| Full monitoring | `bash monitor-all.sh` |

---

## Next Steps

1. Start Docker: `docker compose up -d`
2. Run init: `bash init-scripts/01-setup.sh`
3. Deploy: `bash deploy.sh`
4. Test API: `bash demo-test.sh`
5. Monitor: `bash monitor-all.sh`

**Happy API testing!** 🚀
