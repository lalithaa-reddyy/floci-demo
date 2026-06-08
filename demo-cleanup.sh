#!/bin/bash

echo "Cleaning up..."

# Kill order processor
kill $(cat /tmp/processor.pid 2>/dev/null) 2>/dev/null || true

# Stop Floci
echo "Stopping Floci..."
cd "$(dirname "${BASH_SOURCE[0]}")"
podman-compose down 2>/dev/null || true

echo "Cleanup complete!"
