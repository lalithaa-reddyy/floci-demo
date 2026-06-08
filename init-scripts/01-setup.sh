#!/bin/bash
set -e

# AWS Configuration
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export AWS_ENDPOINT_URL=http://localhost:4566

echo "Waiting for Floci to be ready..."
sleep 5

echo "Creating S3 Bucket: order-receipts"
aws s3 mb s3://order-receipts || true

echo "Creating SQS Queue: orders-queue"
QUEUE_URL=$(aws sqs create-queue --queue-name orders-queue --query 'QueueUrl' --output text)
echo "Queue URL: $QUEUE_URL"

echo "Creating SQS Queue: receipts-queue"
RECEIPTS_QUEUE_URL=$(aws sqs create-queue --queue-name receipts-queue --query 'QueueUrl' --output text)
echo "Receipts Queue URL: $RECEIPTS_QUEUE_URL"

echo "Creating SNS Topic: order-events"
TOPIC_ARN=$(aws sns create-topic --name order-events --query 'TopicArn' --output text)
echo "Topic ARN: $TOPIC_ARN"

echo "Subscribing email to SNS topic: lreddy1@evoketechnologies.com"
aws sns subscribe \
  --topic-arn "$TOPIC_ARN" \
  --protocol email \
  --notification-endpoint lreddy1@evoketechnologies.com || true

echo "Creating Kinesis Stream: order-stream"
aws kinesis create-stream \
  --stream-name order-stream \
  --shard-count 1 || true

echo "Creating DynamoDB Table: Orders"
aws dynamodb create-table \
  --table-name Orders \
  --attribute-definitions AttributeName=orderId,AttributeType=S \
  --key-schema AttributeName=orderId,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST || true

echo "Waiting for DynamoDB table to be active..."
sleep 2

echo "Creating IAM role for Lambda"
ROLE_ARN="arn:aws:iam::000000000000:role/lambda-role"
aws iam create-role \
  --role-name lambda-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
          "Service": "lambda.amazonaws.com"
        },
        "Action": "sts:AssumeRole"
      }
    ]
  }' || true

echo "Attaching policy to lambda-role"
aws iam put-role-policy \
  --role-name lambda-role \
  --policy-name lambda-policy \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Action": [
          "sqs:SendMessage",
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes",
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:Scan",
          "dynamodb:Query",
          "s3:PutObject",
          "s3:GetObject",
          "sns:Publish",
          "kinesis:PutRecord",
          "kinesis:PutRecords",
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ],
        "Resource": "*"
      }
    ]
  }' || true

echo "AWS resources setup completed successfully!"
echo "Queue URL: $QUEUE_URL"
echo "Receipts Queue URL: $RECEIPTS_QUEUE_URL"
echo "Topic ARN: $TOPIC_ARN"
echo "Role ARN: $ROLE_ARN"
