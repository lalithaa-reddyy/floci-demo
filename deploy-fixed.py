#!/usr/bin/env python3
import os
import zipfile
import shutil
import subprocess
import time

os.environ['AWS_ACCESS_KEY_ID'] = 'test'
os.environ['AWS_SECRET_ACCESS_KEY'] = 'test'
os.environ['AWS_DEFAULT_REGION'] = 'us-east-1'
os.environ['AWS_ENDPOINT_URL'] = 'http://localhost:4566'

print("=" * 50)
print("FLOCI PIPELINE - COMPLETE DEPLOYMENT")
print("=" * 50)

# Get role ARN
result = subprocess.run(['aws', 'iam', 'get-role', '--role-name', 'lambda-role', '--query', 'Role.Arn', '--output', 'text'], capture_output=True, text=True)
ROLE_ARN = result.stdout.strip()
print(f"Role ARN: {ROLE_ARN}")

def create_zip_file(directory, zip_name='fn.zip'):
    """Create a zip file of the Lambda function with dependencies"""
    if os.path.exists(zip_name):
        os.remove(zip_name)

    with zipfile.ZipFile(zip_name, 'w', zipfile.ZIP_DEFLATED) as zf:
        for root, dirs, files in os.walk('.'):
            # Skip unwanted directories
            dirs[:] = [d for d in dirs if d not in ['__pycache__', '.git', '.pytest_cache', '*.dist-info']]

            for file in files:
                if file == zip_name or file.endswith('.pyc'):
                    continue

                filepath = os.path.join(root, file)
                arcname = filepath.lstrip('./')

                try:
                    zf.write(filepath, arcname=arcname)
                except Exception as e:
                    print(f"  Warning: Could not add {filepath}: {e}")

def deploy_lambda(function_name, lambda_dir):
    print()
    print("=" * 50)
    print(f"DEPLOYING: {function_name}")
    print("=" * 50)

    orig_dir = os.getcwd()
    os.chdir(lambda_dir)

    print("Installing dependencies...")
    subprocess.run(['pip', 'install', '-r', 'requirements.txt', '-t', '.', '--quiet', '--no-warn-script-location', '--disable-pip-version-check'],
                   capture_output=True)

    print("Creating deployment package...")
    create_zip_file('.')

    print(f"Deleting old function: {function_name}")
    subprocess.run(['aws', 'lambda', 'delete-function', '--function-name', function_name, '--no-cli-pager'],
                   capture_output=True)

    time.sleep(2)

    print(f"Creating Lambda function: {function_name}")
    result = subprocess.run(['aws', 'lambda', 'create-function',
                            '--function-name', function_name,
                            '--runtime', 'python3.12',
                            '--role', ROLE_ARN,
                            '--handler', 'fn.handler',
                            '--zip-file', f'fileb://fn.zip',
                            '--timeout', '60',
                            '--memory-size', '256'],
                           capture_output=True, text=True)

    if result.returncode == 0:
        print(f"✓ {function_name} deployed successfully")
    else:
        print(f"✗ Error deploying {function_name}")
        print(result.stderr)

    os.chdir(orig_dir)

# Deploy Lambda functions
deploy_lambda('order-processor', 'lambdas/order_processor')
deploy_lambda('order-fulfillment', 'lambdas/order_fulfillment')

# Create Event Source Mapping
print()
print("=" * 50)
print("CREATING: Event Source Mapping")
print("=" * 50)

QUEUE_URL = "http://localhost:4566/000000000000/us-east-1/orders-queue"
result = subprocess.run(['aws', 'sqs', 'get-queue-attributes', '--queue-url', QUEUE_URL,
                        '--attribute-names', 'QueueArn', '--query', 'Attributes.QueueArn', '--output', 'text'],
                       capture_output=True, text=True)
QUEUE_ARN = result.stdout.strip()

# Delete old mappings
result = subprocess.run(['aws', 'lambda', 'list-event-source-mappings', '--query', 'EventSourceMappings[].UUID', '--output', 'text'],
                       capture_output=True, text=True)
for uuid in result.stdout.split():
    if uuid and uuid != 'None':
        subprocess.run(['aws', 'lambda', 'delete-event-source-mapping', '--uuid', uuid],
                       capture_output=True)

time.sleep(2)

# Create new mapping
result = subprocess.run(['aws', 'lambda', 'create-event-source-mapping',
                        '--event-source-arn', QUEUE_ARN,
                        '--function-name', 'order-fulfillment',
                        '--batch-size', '10'],
                       capture_output=True, text=True)

print("✓ Event source mapping created")

# Create API Gateway
print()
print("=" * 50)
print("CREATING: API Gateway")
print("=" * 50)

# Delete old API
result = subprocess.run(['aws', 'apigatewayv2', 'get-apis', '--output', 'json'],
                       capture_output=True, text=True)
try:
    apis = eval(result.stdout)
    for api in apis.get('Items', []):
        if api.get('Name') == 'order-api':
            subprocess.run(['aws', 'apigatewayv2', 'delete-api', '--api-id', api['ApiId']],
                           capture_output=True)
            time.sleep(2)
except:
    pass

# Create API
result = subprocess.run(['aws', 'apigatewayv2', 'create-api',
                        '--name', 'order-api',
                        '--protocol-type', 'HTTP',
                        '--query', 'ApiId',
                        '--output', 'text'],
                       capture_output=True, text=True)
API_ID = result.stdout.strip()
print(f"API ID: {API_ID}")

# Get processor ARN
result = subprocess.run(['aws', 'lambda', 'get-function', '--function-name', 'order-processor',
                        '--query', 'Configuration.FunctionArn', '--output', 'text'],
                       capture_output=True, text=True)
PROCESSOR_ARN = result.stdout.strip()
print(f"Processor ARN: {PROCESSOR_ARN}")

# Create integration
result = subprocess.run(['aws', 'apigatewayv2', 'create-integration',
                        '--api-id', API_ID,
                        '--integration-type', 'AWS_PROXY',
                        '--integration-method', 'POST',
                        '--payload-format-version', '2.0',
                        '--target-arn', PROCESSOR_ARN,
                        '--query', 'IntegrationId',
                        '--output', 'text'],
                       capture_output=True, text=True)
INTEGRATION_ID = result.stdout.strip()
print(f"Integration ID: {INTEGRATION_ID}")

# Create route
subprocess.run(['aws', 'apigatewayv2', 'create-route',
                '--api-id', API_ID,
                '--route-key', 'POST /order',
                '--target', f'integrations/{INTEGRATION_ID}'],
               capture_output=True)

# Create stage
subprocess.run(['aws', 'apigatewayv2', 'create-stage',
                '--api-id', API_ID,
                '--stage-name', 'dev',
                '--auto-deploy'],
               capture_output=True)

print("✓ API Gateway created")

# Verification
print()
print("=" * 50)
print("VERIFICATION")
print("=" * 50)

result = subprocess.run(['aws', 'lambda', 'list-functions', '--query', 'Functions[].FunctionName', '--output', 'text'],
                       capture_output=True, text=True)
print(f"\nLambda Functions: {result.stdout.strip()}")

result = subprocess.run(['aws', 'lambda', 'list-event-source-mappings', '--query', 'EventSourceMappings[].FunctionName', '--output', 'text'],
                       capture_output=True, text=True)
print(f"Event Source Mappings: {result.stdout.strip()}")

result = subprocess.run(['aws', 'apigatewayv2', 'get-apis', '--query', 'Items[?Name==`order-api`].ApiId', '--output', 'text'],
                       capture_output=True, text=True)
print(f"API Gateway ID: {result.stdout.strip()}")

print()
print("=" * 50)
print("✓ DEPLOYMENT COMPLETE!")
print("=" * 50)
print("\nNext: Run 'bash test_pipeline.sh'")
