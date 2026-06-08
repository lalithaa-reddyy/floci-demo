# Demo Summary - All You Need to Know

## Answer to Your Questions

### 1. What does replacing Lambda with Python applications do differently?

**Lambda (The Problem)**
- Floci needs to spawn **child containers** via Podman socket
- Windows + Podman container-in-container socket access is **broken**
- Results in: `java.net.ConnectException: Connection refused`

**Python Services (The Solution)**
- Services run **directly on Windows** (no container execution)
- No socket communication needed
- Simple, reliable, debuggable

### 2. Why does the socket issue work with Python but not Lambda?

**Lambda Process:**
```
Floci (in Podman container)
  → Try to access Podman socket (/run/podman/podman.sock)
  → Socket is on Windows host, not accessible from inside container
  → FAILS
```

**Python Process:**
```
Python services run on Windows directly
  → Connect to Floci via network (localhost:4566)
  → Network calls work fine across host/container boundary
  → WORKS
```

### 3. Are we still using the Podman container?

**YES!** Here's the architecture:

```
Windows Machine
├── Podman Container (Floci AWS Emulator)
│   └── Runs: S3, SQS, DynamoDB, Kinesis, SNS
│   └── Accessible on: localhost:4566
│
└── Python Services (running directly on Windows)
    ├── Order Processor (Flask) - port 5001
    └── Fulfillment Worker (background)
    └── Connect to Floci via network calls
```

**Podman is ONLY used for Floci, NOT for Python services.**

---

## All Commands in One Place

### Pre-Demo Setup (Run Once)

```bash
# Check everything is ready
cd c:\Users\lreddy1\floci-order-pipeline
bash demo-check.sh

# Expected output: "All checks passed! Ready for demo."
```

### Demo Execution (3 Terminals)

**Terminal 1: Start Everything**
```bash
cd c:\Users\lreddy1\floci-order-pipeline
bash demo.sh
# Wait for: "DEMO READY!"
```

**Terminal 2: Start Order Processing**
```bash
cd c:\Users\lreddy1\floci-order-pipeline
bash demo-worker.sh
# Watches for orders in SQS
```

**Terminal 3: Run Tests**
```bash
cd c:\Users\lreddy1\floci-order-pipeline
bash demo-test.sh
# Submits 3 test orders automatically
```

### Check Results (Any Terminal)

```bash
# Check orders in DynamoDB
python << 'EOF'
import boto3
db = boto3.resource('dynamodb', endpoint_url='http://localhost:4566', region_name='us-east-1')
for item in db.Table('Orders').scan()['Items']:
    print(f"Order {item['orderId'][:8]}... | ${item['totalAmount']}")
