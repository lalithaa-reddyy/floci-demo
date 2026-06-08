#!/bin/bash

echo "=========================================="
echo "DEMO READINESS CHECK"
echo "=========================================="
echo ""

CHECKS_PASSED=0
CHECKS_FAILED=0

# Check 1: Podman
echo -n "Checking Podman... "
if command -v podman &> /dev/null; then
    echo "OK"
    ((CHECKS_PASSED++))
else
    echo "FAILED"
    echo "  -> Install Podman Desktop"
    ((CHECKS_FAILED++))
fi

# Check 2: Python
echo -n "Checking Python... "
if command -v python &> /dev/null || command -v python3 &> /dev/null; then
    echo "OK"
    ((CHECKS_PASSED++))
else
    echo "FAILED"
    echo "  -> Install Python 3"
    ((CHECKS_FAILED++))
fi

# Check 3: Flask
echo -n "Checking Flask... "
if python -c "import flask" 2>/dev/null; then
    echo "OK"
    ((CHECKS_PASSED++))
else
    echo "MISSING"
    echo "  -> Run: pip install flask"
    ((CHECKS_FAILED++))
fi

# Check 4: Boto3
echo -n "Checking boto3... "
if python -c "import boto3" 2>/dev/null; then
    echo "OK"
    ((CHECKS_PASSED++))
else
    echo "MISSING"
    echo "  -> Run: pip install boto3"
    ((CHECKS_FAILED++))
fi

# Check 5: curl
echo -n "Checking curl... "
if command -v curl &> /dev/null; then
    echo "OK"
    ((CHECKS_PASSED++))
else
    echo "FAILED"
    echo "  -> Install curl"
    ((CHECKS_FAILED++))
fi

# Check 6: Port 5001
echo -n "Checking port 5001... "
if ! lsof -i :5001 &> /dev/null; then
    echo "FREE"
    ((CHECKS_PASSED++))
else
    echo "IN USE"
    echo "  -> Kill process: lsof -ti :5001 | xargs kill -9"
    ((CHECKS_FAILED++))
fi

# Check 7: Port 4566
echo -n "Checking port 4566... "
if ! lsof -i :4566 &> /dev/null; then
    echo "FREE"
    ((CHECKS_PASSED++))
else
    echo "IN USE (may be Floci)"
    ((CHECKS_PASSED++))
fi

# Check 8: Files
echo -n "Checking demo files... "
FILES_OK=true
for file in demo.sh demo-worker.sh demo-test.sh demo-cleanup.sh services/order_processor.py; do
    if [ ! -f "$file" ]; then
        FILES_OK=false
        break
    fi
done

if [ "$FILES_OK" = true ]; then
    echo "OK"
    ((CHECKS_PASSED++))
else
    echo "MISSING"
    echo "  -> Make sure you're in: c:\Users\lreddy1\floci-order-pipeline"
    ((CHECKS_FAILED++))
fi

echo ""
echo "=========================================="
echo "Results: $CHECKS_PASSED passed, $CHECKS_FAILED failed"
echo "=========================================="
echo ""

if [ $CHECKS_FAILED -eq 0 ]; then
    echo "All checks passed! Ready for demo."
    echo ""
    echo "Next steps:"
    echo "  1. bash demo.sh"
    echo "  2. bash demo-worker.sh (in another terminal)"
    echo "  3. bash demo-test.sh (in another terminal)"
    exit 0
else
    echo "Fix the above issues before running demo."
    exit 1
fi
