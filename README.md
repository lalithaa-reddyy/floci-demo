# Floci Local AWS Order Processing Pipeline

A complete serverless order-processing system running entirely on your local machine using **Floci** (a free, open-source AWS emulator) via **Docker/Podman**. This pipeline demonstrates real AWS architecture patterns without cloud costs.

---

## Table of Contents

1. [What is Floci?](#what-is-floci)
2. [Architecture Overview](#architecture-overview)
3. [Project Structure](#project-structure)
4. [Prerequisites](#prerequisites)
5. [Quick Start](#quick-start)
6. [How Everything Works](#how-everything-works)
7. [AWS Services Detailed](#aws-services-detailed)
8. [Lambda Functions](#lambda-functions)
9. [Testing](#testing)
10. [Troubleshooting](#troubleshooting)
11. [Production Considerations](#production-considerations)

---

## What is Floci?

### Overview

**Floci** is a free, open-source local AWS emulator that runs all AWS services inside a container. Unlike real AWS, Floci requires:
- ✅ No AWS account
- ✅ No credentials
- ✅ No internet connection
- ✅ No costs
- ✅ Instant startup
- ✅ Full service compatibility

### Container Details

- **Image**: `docker.io/floci/floci:latest`
- **Default Port**: `4566`
- **Endpoint**: `http://localhost:4566`
- **Storage Mode**: Persistent (survives container restarts)
- **Runtime Environment**: Actual Python/Node.js runtimes for Lambda (not stubbed)

### Why Floci Over LocalStack?

Floci is a **drop-in LocalStack alternative** with:
- Lower memory footprint
- Faster startup
- Simpler configuration
- Better Lambda isolation

### How SDK Calls Work

When you configure an AWS SDK (boto3, AWS CLI, etc.) with `endpoint_url=http://localhost:4566`, all API calls are redirected:

```
Your Code → boto3.client('s3') → http://localhost:4566 → Floci Container → Emulated S3
```

No AWS credentials needed. Use dummy credentials:
```
AWS_ACCESS_KEY_ID=test
AWS_SECRET_ACCESS_KEY=test
```

---

## Architecture Overview

### Data Flow Diagram

```
┌─────────────┐
│ HTTP Client │
└──────┬──────┘
       │ POST /order
       ├─────────────────────────────────────────┐
       │                                         │
       ▼                                         ▼
┌──────────────────┐                   ┌────────────────────┐
│ API Gateway      │                   │ CloudWatch Logs    │
│ (HTTP API v2)    │                   │ (Lambda execution  │
└────────┬─────────┘                   │  logs)             │
         │                             └────────────────────┘
         │ AWS_PROXY integration
         │ payload_format_version: 2.0
         │
         ▼
    ┌────────────────────────────────────────┐
    │ Lambda: order-processor                │
    │ ────────────────────────────────────── │
    │ 1. Parse API Gateway event             │
    │ 2. Validate order payload              │
    │ 3. Generate unique orderId             │
    │ 4. Send to SQS                         │
    │ 5. Put event to Kinesis                │
    │ 6. Return 200 response                 │
    └────────┬───────────────────────────────┘
             │
             ├────────────────────────┐
             │                        │
             ▼                        ▼
      ┌─────────────┐         ┌──────────────┐
      │ SQS Queue   │         │ Kinesis      │
      │orders-queue │         │ order-stream │
      └──────┬──────┘         │ (audit trail)│
             │                └──────────────┘
             │ Event Source Mapping
             │ (Polls every 10 records)
             │
             ▼
      ┌──────────────────────────────────────┐
      │ Lambda: order-fulfillment            │
      │ ──────────────────────────────────── │
      │ 1. Parse SQS message                 │
      │ 2. Write to DynamoDB (Orders table)  │
      │ 3. Upload receipt to S3              │
      │ 4. Publish to SNS                    │
      │ 5. Put event to Kinesis              │
      └────┬──────┬──────────┬──────────────┘
           │      │          │
           ▼      ▼          ▼
      ┌────────┐ ┌────────┐ ┌─────────┐
      │DynamoDB│ │   S3   │ │   SNS   │
      │ Orders │ │order-  │ │ order-  │
      │ table  │ │receipts│ │ events  │
      └────────┘ └────────┘ └─────────┘
```

### Key Concepts

1. **Decoupling**: SQS decouples the API Gateway → Lambda from the fulfillment process, enabling:
   - Reliable message delivery
   - Asynchronous processing
   - Backpressure handling

2. **Fan-out**: SNS allows multiple downstream systems to subscribe to order events without tight coupling.

3. **Audit Trail**: Kinesis captures every event for compliance, analytics, and debugging.

4. **Persistence**: DynamoDB and S3 provide long-term storage for orders and receipts.

---

## Project Structure

```
floci-order-pipeline/
├── compose.yml                 # Podman Compose config for Floci container
│
├── init-scripts/
│   └── 01-setup.sh            # Initialization script (runs on container startup)
│                               # Creates all AWS resources automatically
│
├── lambdas/
│   ├── order_processor/
│   │   ├── fn.py              # Handler for API Gateway → SQS + Kinesis
│   │   ├── requirements.txt    # Dependencies (boto3, powertools)
│   │   └── fn.zip             # Zipped deployment package (generated)
│   │
│   └── order_fulfillment/
│       ├── fn.py              # Handler for SQS → DynamoDB + S3 + SNS + Kinesis
│       ├── requirements.txt    # Dependencies (boto3, powertools)
│       └── fn.zip             # Zipped deployment package (generated)
│
├── deploy.sh                   # Deploys Lambda functions and API Gateway
├── test_pipeline.sh            # End-to-end test suite
├── README.md                   # This file
└── floci-data/                 # Persistent storage volume (auto-created)
    └── (AWS state persisted here)
```

---

## Prerequisites

### Required Software

1. **Docker or Podman**
   - Docker Desktop (Windows/Mac): https://www.docker.com/products/docker-desktop
   - Podman (Linux): `sudo apt install podman podman-compose`

2. **AWS CLI v2**
   ```bash
   # Windows (via Chocolatey)
   choco install awscli

   # macOS
   brew install awscli

   # Linux
   sudo apt install awscli
   ```

3. **Python 3.12+**
   - Required for Lambda local testing
   - Download: https://www.python.org/downloads/

4. **curl** (for HTTP testing)
   - Usually pre-installed on Linux/macOS
   - Windows: `choco install curl` or use Git Bash

### System Requirements

- **Memory**: 2+ GB available (Floci container uses ~500 MB)
- **Disk Space**: 2 GB for container and data
- **Ports**: 4566 must be available

### Verify Prerequisites

```bash
docker --version
podman --version
aws --version
python --version
curl --version
```

---

## Quick Start

### Step 1: Clone/Setup Project

```bash
cd C:\Users\lreddy1\floci-order-pipeline
```

### Step 2: Start Floci Container

```bash
# Using Docker Compose
docker-compose up -d

# Or using Podman Compose
podman-compose up -d
```

**Verify startup:**
```bash
curl http://localhost:4566
# Should return HTTP 200 with Floci welcome message
```

**Check container logs:**
```bash
docker logs floci
```

### Step 3: Setup AWS Resources

The `01-setup.sh` script runs automatically when the container starts, but you can also run it manually:

```bash
bash init-scripts/01-setup.sh
```

This creates:
- ✅ S3 bucket: `order-receipts`
- ✅ SQS queue: `orders-queue`
- ✅ DynamoDB table: `Orders`
- ✅ SNS topic: `order-events`
- ✅ Kinesis stream: `order-stream`
- ✅ IAM role for Lambda

### Step 4: Deploy Lambda Functions

```bash
bash deploy.sh
```

This:
1. Packages both Lambda functions with dependencies
2. Uploads them to Floci
3. Creates event source mapping (SQS → Lambda)
4. Creates API Gateway with route `POST /order`

### Step 5: Test the Pipeline

```bash
bash test_pipeline.sh
```

This comprehensive test:
- Verifies Floci connectivity
- Checks all AWS resources exist
- Sends a sample order
- Verifies data in DynamoDB, S3, Kinesis
- Generates a test report

### Expected Output

```
✓ Floci is reachable
✓ Queue found: http://localhost:4566/000000000000/us-east-1/orders-queue
✓ DynamoDB table is active
✓ S3 bucket exists
✓ Kinesis stream is active
✓ Order submitted successfully
  Order ID: a1b2c3d4-e5f6-7890-abcd-ef1234567890
✓ Orders found in DynamoDB
Orders in DynamoDB: 1
Receipts in S3: 1
Events in Kinesis: 2 (ORDER_RECEIVED + ORDER_FULFILLED)
```

---

## How Everything Works

### 1. Order Submission Flow

#### Client sends POST request:
```bash
curl -X POST http://localhost:4566/restapis/{API_ID}/dev/_user_request_/order \
  -H "Content-Type: application/json" \
  -d '{
    "customerId": "CUST-001",
    "items": [
      {"sku": "ITEM-A", "quantity": 2, "price": 49.99}
    ],
    "shippingAddress": "123 Main St, Hyderabad, India"
  }'
```

#### API Gateway receives and transforms:
API Gateway (HTTP API v2) wraps the JSON body in an event envelope:

```json
{
  "version": "2.0",
  "routeKey": "POST /order",
  "rawPath": "/order",
  "headers": {
    "content-type": "application/json"
  },
  "requestContext": {
    "http": {
      "method": "POST",
      "path": "/order",
      "sourceIp": "127.0.0.1"
    }
  },
  "body": "{\"customerId\":\"CUST-001\",...}",
  "isBase64Encoded": false
}
```

#### Lambda: order-processor processes:
1. **Parse** `event['body']` as JSON
2. **Validate**:
   - All required fields present
   - Items is non-empty list
   - Each item has sku, quantity, price
3. **Generate** unique `orderId` (UUID v4)
4. **Send to SQS**: Full order payload with orderId
5. **Send to Kinesis**: EVENT_RECEIVED event for audit trail
6. **Return** 200 response with orderId

```python
response = {
    "statusCode": 200,
    "headers": {"Content-Type": "application/json"},
    "body": json.dumps({
        "orderId": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
        "status": "received",
        "message": "Order received and queued for processing"
    }),
    "isBase64Encoded": False
}
```

### 2. Order Processing Flow

#### SQS Event Source Mapping:
- Lambda automatically polls `orders-queue` every 10 seconds (configurable)
- Retrieves up to 10 messages (batch size)
- Invokes `order-fulfillment` Lambda with batch

#### Lambda: order-fulfillment processes each message:

**For each order in the batch:**

1. **Parse SQS message body** to get full order + orderId
2. **Store in DynamoDB**:
   - Table: `Orders`
   - Primary key: `orderId`
   - Status: `FULFILLED`
   - Metadata: customerId, totalAmount, itemCount, timestamp

3. **Upload receipt to S3**:
   - Bucket: `order-receipts`
   - Key: `{orderId}.json`
   - Content: Formatted JSON with order details

4. **Publish to SNS**:
   - Topic: `order-events`
   - Message: ORDER_FULFILLED event with metadata
   - Allows multiple subscribers (e.g., email service, notification service)

5. **Put to Kinesis**:
   - Stream: `order-stream`
   - Event: ORDER_FULFILLED with orderId, customerId, timestamp
   - Partition key: orderId (ensures same order's events stay together)

#### Batch Response:
```python
{
    "batchItemFailures": [
        # Any failed message IDs for retry
        {"itemId": "message-id-of-failed-messages"}
    ]
}
```

Lambda uses native batch failure handling. Failed messages remain in the queue and are retried automatically.

### 3. Data Persistence

#### DynamoDB (Orders Table)
```json
{
  "orderId": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "customerId": "CUST-001",
  "totalAmount": 119.97,
  "shippingAddress": "123 Main St, Hyderabad, India",
  "status": "FULFILLED",
  "itemCount": 2,
  "fulfilledAt": "2026-05-29T17:45:30.123456",
  "items": "[{\"sku\": \"ITEM-A\", \"quantity\": 2, \"price\": 49.99}, ...]"
}
```

#### S3 Receipt (order-receipts/{orderId}.json)
```json
{
  "orderId": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "customerId": "CUST-001",
  "items": [
    {"sku": "ITEM-A", "quantity": 2, "price": 49.99},
    {"sku": "ITEM-B", "quantity": 1, "price": 19.99}
  ],
  "totalAmount": 119.97,
  "shippingAddress": "123 Main St, Hyderabad, India",
  "status": "FULFILLED",
  "generatedAt": "2026-05-29T17:45:30.123456"
}
```

### 4. Event Audit Trail

#### Kinesis Events (order-stream)
Each order generates **2 events**:

**Event 1: ORDER_RECEIVED** (by order-processor Lambda)
```json
{
  "eventType": "ORDER_RECEIVED",
  "orderId": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "customerId": "CUST-001",
  "timestamp": "2026-05-29T17:45:25.000000"
}
```

**Event 2: ORDER_FULFILLED** (by order-fulfillment Lambda)
```json
{
  "eventType": "ORDER_FULFILLED",
  "orderId": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "customerId": "CUST-001",
  "totalAmount": 119.97,
  "itemCount": 2,
  "timestamp": "2026-05-29T17:45:30.123456"
}
```

All events are **immutable**, making Kinesis perfect for compliance audits.

---

## AWS Services Detailed

### 1. API Gateway (HTTP API v2)

**What it is**: Public HTTP entry point for the pipeline.

**Configuration**:
- **Protocol**: HTTP (not REST API)
- **Route**: `POST /order`
- **Integration**: `AWS_PROXY` (passes raw event to Lambda)
- **Payload Format**: `2.0` (recommended, modern format)
- **Stage**: `dev` with auto-deployment

**Why HTTP API (not REST API)?**
- 40% cheaper in AWS
- Lower latency
- Simpler configuration
- Native support for `AWS_PROXY` format

**Invoke URL Pattern**:
```
http://localhost:4566/restapis/{API_ID}/dev/_user_request_/order
```

**Response Format**:
```json
{
  "statusCode": 200,
  "headers": {"Content-Type": "application/json"},
  "body": "{...JSON string...}",
  "isBase64Encoded": false
}
```

### 2. SQS (Simple Queue Service)

**What it is**: Managed message queue for asynchronous job processing.

**Queue: orders-queue**
- **Visibility Timeout**: 60 seconds (time Lambda has to process)
- **Message Retention**: 14 days (default)
- **Delivery Guarantee**: At-least-once (messages might be delivered multiple times)
- **Batch Size**: 10 (Lambda processes up to 10 messages per invocation)

**Why SQS?**
- Decouples API from processing
- Handles backpressure (queue gets long if processing is slow)
- Automatic retries for failed messages
- Scales to millions of messages

**Message Structure**:
```json
{
  "orderId": "uuid",
  "customerId": "CUST-001",
  "items": [...],
  "totalAmount": 119.97,
  "shippingAddress": "...",
  "status": "RECEIVED",
  "timestamp": "ISO-8601"
}
```

**Visibility Timeout Explained**:
1. Message delivered to Lambda → hidden for 60s
2. Lambda processes → returns success → message deleted
3. Lambda crashes → not deleted → visible again after 60s → retry

### 3. DynamoDB

**What it is**: NoSQL database for fast, scalable order lookups.

**Table: Orders**
- **Primary Key**: `orderId` (Partition Key)
- **Billing Mode**: PAY_PER_REQUEST (auto-scaling, pay-per-request)
- **Items**: Fulfilled order records with metadata
- **Use Case**: Real-time order lookups by orderId

**Schema**:
```
orderId (S, PK) → {
  customerId (S),
  totalAmount (N),
  shippingAddress (S),
  status (S),
  itemCount (N),
  fulfilledAt (S),
  items (S, JSON string)
}
```

**Why DynamoDB?**
- Sub-10ms latency
- Auto-scaling
- No database to manage
- Built-in high availability

**Access Patterns**:
```bash
# Get single order
aws dynamodb get-item --table-name Orders \
  --key '{"orderId": {"S": "a1b2c3d4-..."}}'

# Scan all orders
aws dynamodb scan --table-name Orders

# Query by status (requires GSI, not in this setup)
# In production, add GSI on status + timestamp
```

### 4. S3 (Simple Storage Service)

**What it is**: Object storage for receipts and files.

**Bucket: order-receipts**
- **Objects**: JSON receipt files
- **Key Format**: `{orderId}.json`
- **Storage Class**: STANDARD (default)
- **Versioning**: Disabled (for this demo)
- **Encryption**: Server-side (default)

**Why S3?**
- Unlimited scalability
- 99.999999999% durability (11 9's)
- Built-in versioning and lifecycle policies
- Perfect for immutable receipts

**Access Patterns**:
```bash
# Upload receipt
aws s3 cp receipt.json s3://order-receipts/{orderId}.json

# List all receipts
aws s3 ls s3://order-receipts/ --recursive

# Download receipt
aws s3 cp s3://order-receipts/{orderId}.json receipt.json
```

### 5. SNS (Simple Notification Service)

**What it is**: Publish-subscribe messaging for fan-out notifications.

**Topic: order-events**
- **Subscribers**: Can be email, SMS, HTTP, Lambda, SQS, etc.
- **Message Format**: JSON
- **Subject**: Human-readable message title
- **Use Case**: Notify external systems of order completion

**Why SNS?**
- Decouples publishers from subscribers
- Supports multiple delivery protocols
- No subscribers needed at publish time
- Add subscribers without changing code

**Example SNS Subscription Flow**:
```
order-fulfillment publishes to SNS topic
              ↓
    ┌─────────┼─────────┐
    ↓         ↓         ↓
  Email      SMS     Notification Service
           Subscribers
```

In this pipeline, we publish but don't subscribe (can add later without changing code).

### 6. Kinesis Data Streams

**What it is**: Real-time event streaming for audit trails and analytics.

**Stream: order-stream**
- **Shards**: 1 (single partition, sufficient for dev)
- **Retention Period**: 24 hours (default)
- **Event Format**: JSON
- **Partition Key**: `orderId` (ensures order events stay ordered)
- **Use Case**: Immutable audit trail, compliance, analytics

**Why Kinesis?**
- Ordered events per partition key
- Immutable records (vs. SQS which deletes)
- Real-time analytics consumers
- Perfect for compliance audits

**Access Patterns**:
```bash
# Get shard iterator
aws kinesis get-shard-iterator \
  --stream-name order-stream \
  --shard-id shardId-000000000000 \
  --shard-iterator-type TRIM_HORIZON

# Get records
aws kinesis get-records --shard-iterator <iterator>
```

### 7. CloudWatch Logs

**What it is**: Centralized logging for Lambda executions.

**Log Groups**:
- `/aws/lambda/order-processor`
- `/aws/lambda/order-fulfillment`

**Why CloudWatch?**
- Automatic log capture from Lambda
- Queryable logs via CloudWatch Insights
- Log retention policies
- Metric generation from logs

**Access Logs**:
```bash
# View recent logs
aws logs tail /aws/lambda/order-processor --follow

# Describe log groups
aws logs describe-log-groups
```

---

## Lambda Functions

### Lambda 1: order-processor

**Trigger**: HTTP API Gateway `POST /order`

**Runtime**: Python 3.12

**Memory**: 256 MB

**Timeout**: 60 seconds

**Environment Variables**: None (hardcoded for simplicity)

**Code Flow**:
```
1. Receive API Gateway event (v2 format)
2. Parse body JSON
   ├─ If base64 encoded → decode
   └─ Else → parse directly
3. Validate payload
   ├─ Check required fields: customerId, items, shippingAddress
   ├─ Validate items list (non-empty)
   └─ Validate each item: sku, quantity, price
4. Generate unique orderId (UUID v4)
5. Create full order payload with metadata
6. Send to SQS (orders-queue)
   ├─ If success → continue
   └─ If failure → return 500 error
7. Send to Kinesis (order-stream)
   ├─ Event: ORDER_RECEIVED
   ├─ Partition key: orderId
   └─ If failure → log but don't fail
8. Return 200 response
   └─ Body: {"orderId": "...", "status": "received"}
```

**Error Handling**:
- **400 Bad Request**: Missing/invalid fields
- **500 Internal Server Error**: AWS service failures (except Kinesis)
- **Validation**: Happens before any AWS calls

**Logging**:
Uses `aws-lambda-powertools` Logger for structured JSON logging:
```json
{
  "level": "INFO",
  "message": "Received event: {...}",
  "timestamp": "2026-05-29T17:45:25Z",
  "service": "order-processor"
}
```

**Dependencies**:
- `boto3`: AWS SDK for Python
- `aws-lambda-powertools`: AWS Lambda logging/tracing framework

### Lambda 2: order-fulfillment

**Trigger**: SQS Event Source Mapping on `orders-queue`

**Runtime**: Python 3.12

**Memory**: 256 MB

**Timeout**: 60 seconds

**Batch Size**: 10 messages

**Code Flow** (for each SQS record):
```
1. Receive SQS event with 1-10 messages
2. For each message:
   a. Parse message body JSON
   b. Extract orderId, customerId, items, etc.
   c. Write to DynamoDB (Orders table)
      └─ Status: FULFILLED
   d. Upload receipt to S3
      └─ Key: {orderId}.json
   e. Publish to SNS (order-events)
      └─ Subject: "Order {orderId} Fulfilled"
   f. Put to Kinesis (order-stream)
      └─ Event: ORDER_FULFILLED
   g. If any step fails → add to failures list
3. Return batch response
   └─ batchItemFailures: [list of failed message IDs]
```

**Batch Failure Handling**:
- Each message processed independently
- If DynamoDB write fails → message added to `batchItemFailures`
- Failed messages return to queue for retry
- Successfully processed messages deleted immediately

**Error Strategy**:
- **Partial batch failures**: Some succeed, some fail (both get handled)
- **Kinesis failures**: Logged but don't fail the message (fire-and-forget)
- **S3 failures**: Cause message failure → retry
- **SNS failures**: Cause message failure → retry
- **DynamoDB failures**: Cause message failure → retry

**Idempotency**:
- Lambda might process same message twice (at-least-once delivery)
- DynamoDB put-item is idempotent (overwrites previous record)
- S3 put-object is idempotent (overwrites previous receipt)
- Safe to retry without side effects

---

## Testing

### Manual Testing

#### Test 1: Health Check
```bash
curl http://localhost:4566
# Expected: 200 OK + Floci welcome message
```

#### Test 2: Send an Order
```bash
curl -X POST \
  http://localhost:4566/restapis/{API_ID}/dev/_user_request_/order \
  -H "Content-Type: application/json" \
  -d '{
    "customerId": "CUST-TEST-001",
    "items": [
      {"sku": "TEST-ITEM-1", "quantity": 1, "price": 99.99}
    ],
    "shippingAddress": "Test Address, Test City"
  }'

# Expected Response:
# {
#   "statusCode": 200,
#   "headers": {"Content-Type": "application/json"},
#   "body": "{\"orderId\": \"...\", \"status\": \"received\"}"
# }
```

#### Test 3: Verify Order in DynamoDB
```bash
aws dynamodb scan --table-name Orders
# Expected: Table contains your order with status=FULFILLED
```

#### Test 4: Verify Receipt in S3
```bash
aws s3 ls s3://order-receipts/
# Expected: JSON receipt file for your orderId
```

#### Test 5: Verify Kinesis Events
```bash
# Get shard iterator
SHARD_ITERATOR=$(aws kinesis get-shard-iterator \
  --stream-name order-stream \
  --shard-id shardId-000000000000 \
  --shard-iterator-type TRIM_HORIZON \
  --query 'ShardIterator' \
  --output text)

# Get records
aws kinesis get-records --shard-iterator $SHARD_ITERATOR

# Expected: 2 events (ORDER_RECEIVED + ORDER_FULFILLED)
```

### Automated Testing

Run the comprehensive test suite:
```bash
bash test_pipeline.sh
```

This tests:
1. ✅ Floci connectivity
2. ✅ All AWS resources exist
3. ✅ Send sample order
4. ✅ DynamoDB persistence
5. ✅ S3 storage
6. ✅ Kinesis events
7. ✅ Sample record inspection

---

## Troubleshooting

### Issue 1: Container won't start

**Symptom**:
```
Error response from daemon: failed to create shim
```

**Solution**:
```bash
# Ensure Docker daemon is running
docker ps

# Check system resources
docker stats

# Increase Docker memory (Settings → Resources)
# Minimum 2 GB recommended
```

### Issue 2: AWS CLI commands fail with "Unable to locate credentials"

**Symptom**:
```
botocore.exceptions.NoCredentialsError
```

**Solution**:
```bash
# Set environment variables
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

# Or configure AWS CLI
aws configure
# Access Key: test
# Secret Access Key: test
# Region: us-east-1
# Output: json
```

### Issue 3: Lambda function not responding to API Gateway

**Symptom**:
```
curl: (52) Empty reply from server
```

**Solution**:
```bash
# Check Lambda function exists
aws lambda list-functions

# Verify integration
aws apigatewayv2 get-integration --api-id {API_ID} --integration-id {INTEGRATION_ID}

# Redeploy
bash deploy.sh
```

### Issue 4: SQS messages not being processed

**Symptom**:
```
Message count in queue stays at N
```

**Solution**:
```bash
# Check event source mapping
aws lambda list-event-source-mappings

# View Lambda logs
aws logs tail /aws/lambda/order-fulfillment --follow

# Check for errors
docker logs floci | grep -i error
```

### Issue 5: DynamoDB table stuck in CREATING

**Symptom**:
```
TableStatus: CREATING (after 5+ minutes)
```

**Solution**:
```bash
# Delete and recreate
aws dynamodb delete-table --table-name Orders

# Wait 5 seconds
sleep 5

# Recreate
bash init-scripts/01-setup.sh
```

### Debug Commands

```bash
# View all Lambda logs
aws logs tail /aws/lambda --follow

# Check Queue status
aws sqs get-queue-attributes \
  --queue-url "http://localhost:4566/000000000000/us-east-1/orders-queue" \
  --attribute-names All

# Check DynamoDB table schema
aws dynamodb describe-table --table-name Orders

# List all S3 objects
aws s3api list-objects-v2 --bucket order-receipts

# Check Kinesis stream details
aws kinesis describe-stream --stream-name order-stream

# View container logs
docker logs floci -f

# Get container shell
docker exec -it floci /bin/bash
```

---

## Production Considerations

### Scaling Issues (This is Dev, Not Production!)

1. **Single SQS Queue**: In production, partition by region/customer
2. **Single Lambda**: Auto-scaling is built-in, but cold-starts happen
3. **DynamoDB**: Single partition key (orderId) works for dev; add GSI for queries
4. **Kinesis**: Single shard; use auto-scaling in production
5. **Lambda Timeout**: 60s is short; increase to 300s for large orders

### Security Enhancements

1. **VPC Lambda**: Place Lambdas in VPC for database access
2. **KMS Encryption**: Encrypt S3, DynamoDB at rest
3. **IAM Policies**: Replace wildcard permissions with specific resources
4. **API Authentication**: Add API Key or OAuth to API Gateway
5. **Logging**: Send logs to centralized system (CloudWatch Logs Insights)

### Reliability Improvements

1. **DynamoDB Backups**: Enable point-in-time recovery
2. **S3 Versioning**: Enable to track receipt changes
3. **SQS Dead Letter Queue**: Route failed messages for investigation
4. **Lambda Concurrency**: Set reserved concurrency to prevent throttling
5. **Monitoring**: Add CloudWatch alarms for queue depth, Lambda errors

### Cost Optimization (Real AWS)

1. **Savings Plans**: Commit to compute usage
2. **Spot Lambda**: Use Spot for non-critical workloads (cheaper)
3. **S3 Lifecycle**: Move old receipts to Glacier
4. **DynamoDB On-Demand**: Pay per request instead of provisioned capacity
5. **Reserved Capacity**: For predictable workloads

### Performance Optimizations

1. **Lambda Layers**: Share dependencies across functions
2. **Connection Pooling**: Reuse boto3 clients (don't create per invocation)
3. **Batch Writes**: Use DynamoDB batch operations
4. **CloudFront**: Cache receipts in front of S3
5. **Lambda Memory**: More memory = faster CPU (up to a point)

### Compliance & Audit

1. **Kinesis Records**: Immutable audit trail (we have this!)
2. **S3 Object Lock**: Prevent deletion of receipts
3. **CloudTrail**: Log all API calls (not available in Floci)
4. **Data Retention**: Set lifecycle policies on all services
5. **Encryption**: Use KMS keys per compliance requirements

---

## Common Commands Reference

### Container Management
```bash
# Start
docker-compose up -d
podman-compose up -d

# Stop
docker-compose down
podman-compose down

# Logs
docker-compose logs -f
podman-compose logs -f

# Remove containers + volumes
docker-compose down -v
podman-compose down -v
```

### AWS Resource Queries
```bash
# List all Lambda functions
aws lambda list-functions

# List all queues
aws sqs list-queues

# Describe DynamoDB table
aws dynamodb describe-table --table-name Orders

# List S3 buckets
aws s3 ls

# Describe Kinesis stream
aws kinesis describe-stream --stream-name order-stream

# Get SNS topics
aws sns list-topics

# List API Gateways
aws apigatewayv2 get-apis
```

### Cleanup
```bash
# Delete everything (destructive!)
bash init-scripts/01-setup.sh  # Then delete resources

# Or delete container with data
docker-compose down -v
```

---

## FAQ

**Q: Can I use this in production?**
A: No. Floci is for local development only. Use real AWS for production.

**Q: How do I add more Lambda functions?**
A: Add to `lambdas/` directory, create requirements.txt, and update deploy.sh.

**Q: How do I add authentication?**
A: Add API Key to API Gateway or use AWS Cognito (not in this setup).

**Q: Can I run this on Windows?**
A: Yes! Docker Desktop works on Windows. Just use `docker-compose` instead of `podman-compose`.

**Q: How do I debug Lambda errors?**
A: Run `aws logs tail /aws/lambda/<function-name> --follow`

**Q: What happens if a Lambda crashes?**
A: SQS message goes back to queue for automatic retry (configurable).

**Q: How do I extend this pipeline?**
A: Add more Lambda functions, SNS subscribers, or S3 processing via S3 Events.

---

## Summary

This pipeline demonstrates **real AWS serverless patterns**:
- ✅ Decoupled async processing (SQS)
- ✅ Reliable message delivery
- ✅ Multiple data stores (DynamoDB, S3)
- ✅ Event fan-out (SNS)
- ✅ Immutable audit trail (Kinesis)
- ✅ Automatic scaling
- ✅ Zero infrastructure management

Everything runs locally for **free** with **zero costs**, making it perfect for learning, prototyping, and testing before deploying to real AWS.

---

## Resources

- **Floci Documentation**: https://github.com/getfloci/floci
- **AWS Lambda Best Practices**: https://docs.aws.amazon.com/lambda/latest/dg/best-practices.html
- **boto3 Documentation**: https://boto3.amazonaws.com/v1/documentation/api/latest/index.html
- **AWS Architecture Icons**: https://aws.amazon.com/architecture/icons/
- **LocalStack (Alternative)**: https://localstack.cloud/

---

**Created**: 2026-05-29
**Author**: Claude Code
**Version**: 1.0

