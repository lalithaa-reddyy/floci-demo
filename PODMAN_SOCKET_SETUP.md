# Podman Socket Setup Guide

## What is the Podman Socket?

The Podman socket allows container applications (like Floci) to communicate with the Podman daemon to launch and manage containers. Lambda functions in Floci need this socket to execute.

---

## Finding Your Podman Socket

### Linux Systems

#### 1. **Find the Socket Path**
```bash
# System-wide socket
echo $XDG_RUNTIME_DIR/podman/podman.sock

# Or check if it exists
ls -la /run/podman/podman.sock

# Or for user session
ls -la $XDG_RUNTIME_DIR/podman/podman.sock
```

**Output Example:**
```
/run/podman/podman.sock
```

#### 2. **Verify Socket is Running**
```bash
# Check if Podman socket service is active
systemctl --user status podman.socket

# Or check the socket exists
test -S /run/podman/podman.sock && echo "Socket exists" || echo "Socket not found"
```

#### 3. **If Socket Doesn't Exist, Enable It**
```bash
# Enable the Podman socket service
systemctl --user enable podman.socket

# Start it
systemctl --user start podman.socket

# Verify
systemctl --user status podman.socket
```

---

### macOS Systems

#### 1. **If Using Podman Machine**
```bash
# Start Podman machine
podman machine start

# Get the socket path
podman info --format='{{.Host.RemoteSocket.Path}}'

# Example output:
# /Users/username/.local/share/containers/podman/machine/podman.sock
```

#### 2. **Check Socket Location**
```bash
# Typical locations
ls -la ~/.local/share/containers/podman/machine/podman.sock
ls -la /var/run/podman/podman.sock
```

#### 3. **If Using Docker (not Podman)**
```bash
# Docker Desktop for Mac uses
/var/run/docker.sock
```

---

### Windows Systems (WSL2 or Podman Desktop)

#### Option 1: **Podman Desktop (Recommended)**
```powershell
# Podman Desktop automatically manages the socket
# Socket is available at: \\.\pipe\podman-machine-default

# Or through WSL2:
wsl podman info --format='{{.Host.RemoteSocket.Path}}'
```

#### Option 2: **WSL2 with Podman**
```powershell
# In WSL2 terminal:
wsl

# Inside WSL2:
echo $XDG_RUNTIME_DIR/podman/podman.sock

# Typical location:
/run/podman/podman.sock
```

#### Option 3: **Docker Desktop for Windows**
```powershell
# Docker Desktop uses the Docker socket
# Available at: \\.\pipe\docker_engine
```

---

## Socket Configuration for Floci

### For Docker/Podman via Docker Compose

#### 1. **Update your compose.yml**
```yaml
services:
  floci:
    image: docker.io/floci/floci:latest
    container_name: floci
    ports:
      - "4566:4566"
    environment:
      - FLOCI_STORAGE_MODE=persistent
    volumes:
      # Mount the socket for Lambda execution
      - /var/run/docker.sock:/var/run/docker.sock  # For Docker
      # OR
      - /run/podman/podman.sock:/var/run/docker.sock  # For Podman
      
      # Keep your existing volumes
      - ./floci-data:/var/lib/floci
      - ./init-scripts:/etc/floci/init
```

#### 2. **Linux-Specific (Podman)**
```yaml
services:
  floci:
    image: docker.io/floci/floci:latest
    container_name: floci
    ports:
      - "4566:4566"
    environment:
      - FLOCI_STORAGE_MODE=persistent
    volumes:
      - /run/podman/podman.sock:/var/run/docker.sock  # Podman socket
      - ./floci-data:/var/lib/floci
      - ./init-scripts:/etc/floci/init
    user: root  # Required for Podman socket access
```

#### 3. **macOS (Podman Machine)**
```yaml
services:
  floci:
    image: docker.io/floci/floci:latest
    container_name: floci
    ports:
      - "4566:4566"
    environment:
      - FLOCI_STORAGE_MODE=persistent
    volumes:
      # Podman machine socket path
      - ~/.local/share/containers/podman/machine/podman.sock:/var/run/docker.sock
      - ./floci-data:/var/lib/floci
      - ./init-scripts:/etc/floci/init
```

#### 4. **Windows (Podman Desktop)**
```yaml
services:
  floci:
    image: docker.io/floci/floci:latest
    container_name: floci
    ports:
      - "4566:4566"
    environment:
      - FLOCI_STORAGE_MODE=persistent
    volumes:
      # For Podman Desktop on Windows (via WSL2)
      - /run/podman/podman.sock:/var/run/docker.sock
      - ./floci-data:/var/lib/floci
      - ./init-scripts:/etc/floci/init
```

---

## Getting Socket Information Commands

### Create a Script to Auto-Detect Socket

#### `get-socket-path.sh`
```bash
#!/bin/bash

echo "=== Detecting Socket Path ==="
echo ""

# Check if Docker is available
if command -v docker &> /dev/null; then
    echo "Docker detected:"
    echo "  Socket: /var/run/docker.sock"
    ls -la /var/run/docker.sock 2>/dev/null && echo "  Status: ✓ Exists"
    echo ""
fi

# Check if Podman is available
if command -v podman &> /dev/null; then
    echo "Podman detected:"
    
    # Check XDG_RUNTIME_DIR socket
    PODMAN_SOCKET="$XDG_RUNTIME_DIR/podman/podman.sock"
    echo "  Socket: $PODMAN_SOCKET"
    test -S "$PODMAN_SOCKET" && echo "  Status: ✓ Exists" || echo "  Status: ✗ Not found"
    
    # Check /run socket
    if test -S /run/podman/podman.sock; then
        echo "  Also available at: /run/podman/podman.sock ✓"
    fi
    
    # Check machine socket (macOS)
    if [ -d ~/.local/share/containers/podman/machine ]; then
        MACHINE_SOCK=~/.local/share/containers/podman/machine/podman.sock
        test -S "$MACHINE_SOCK" && echo "  Machine socket: $MACHINE_SOCK ✓"
    fi
    
    echo ""
fi

# Check Podman socket service status (Linux)
if command -v systemctl &> /dev/null; then
    echo "Socket Service Status:"
    systemctl --user status podman.socket 2>/dev/null | grep -E "Active|loaded"
    echo ""
fi

echo "=== Summary ==="
if test -S /var/run/docker.sock; then
    echo "Use: /var/run/docker.sock (Docker)"
elif test -S /run/podman/podman.sock; then
    echo "Use: /run/podman/podman.sock (Podman)"
elif test -S "$XDG_RUNTIME_DIR/podman/podman.sock"; then
    echo "Use: \$XDG_RUNTIME_DIR/podman/podman.sock (Podman user session)"
else
    echo "ERROR: No socket found"
    echo "Make sure Podman or Docker daemon is running"
fi
```

**Run it:**
```bash
bash get-socket-path.sh
```

---

## Step-by-Step: Complete Setup

### Step 1: Find Your Socket
```bash
# Linux
ls -la /run/podman/podman.sock
ls -la /var/run/docker.sock

# macOS
podman info --format='{{.Host.RemoteSocket.Path}}'

# Windows (WSL2)
wsl ls -la /run/podman/podman.sock
```

### Step 2: Update compose.yml
```bash
# Backup original
cp compose.yml compose.yml.backup

# Edit compose.yml and add socket mount (see templates above)
nano compose.yml
```

### Step 3: Verify Socket Access
```bash
# Check socket exists and is readable
stat /run/podman/podman.sock

# Or for Docker
stat /var/run/docker.sock
```

### Step 4: Start Floci with Socket
```bash
# Start container
docker compose up -d

# Or with Podman
podman-compose up -d

# Verify Floci is running
curl http://localhost:4566
```

### Step 5: Test Lambda Execution
```bash
# Deploy and test
bash deploy.sh
bash demo-test.sh

# Check if Lambda executed (look for logs)
aws logs tail /aws/lambda/order-fulfillment --follow
```

---

## Troubleshooting Socket Issues

### Problem: Socket Not Found
```bash
# Solution 1: Check if daemon is running
podman ps
docker ps

# Solution 2: Start the socket service (Linux)
systemctl --user start podman.socket
systemctl --user enable podman.socket

# Solution 3: Start Podman machine (macOS)
podman machine start
```

### Problem: Permission Denied
```bash
# Solution: Use root or add user to docker group (Docker)
sudo usermod -aG docker $USER

# For Podman (Linux)
sudo chmod 666 /run/podman/podman.sock

# Or run container as root
docker compose exec -u root floci bash
```

### Problem: Lambda Not Executing
```bash
# Check if socket is mounted in container
docker exec floci ls -la /var/run/docker.sock

# Check Floci logs
docker logs floci

# Verify Docker is available inside container
docker exec floci docker ps
```

### Problem: "Cannot connect to daemon"
```bash
# Ensure socket path is correct in compose.yml
grep "docker.sock\|podman.sock" compose.yml

# Verify socket exists
test -S /run/podman/podman.sock && echo "OK" || echo "Not found"
```

---

## Configuration Examples by OS

### Linux + Podman (Recommended)
```yaml
volumes:
  - /run/podman/podman.sock:/var/run/docker.sock
```

### Linux + Docker
```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock
```

### macOS + Podman Machine
```yaml
volumes:
  - ~/.local/share/containers/podman/machine/podman.sock:/var/run/docker.sock
```

### macOS + Docker Desktop
```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock
```

### Windows + Podman Desktop (via WSL2)
```yaml
volumes:
  - /run/podman/podman.sock:/var/run/docker.sock
```

---

## Socket IDs vs Socket Paths

### What You Actually Need
The "Socket ID" isn't really a unique ID—it's the **socket file path**:

| System | Socket Path | What It Is |
|--------|------------|-----------|
| Docker | `/var/run/docker.sock` | Unix socket file (inode) |
| Podman (Linux) | `/run/podman/podman.sock` | Unix socket file (inode) |
| Podman (macOS) | `~/.local/share/containers/podman/machine/podman.sock` | Unix socket file (inode) |
| Windows Named Pipe | `\\.\pipe\podman-machine-default` | Windows named pipe |

### How Containers Communicate
When you mount the socket:
```
Host: /run/podman/podman.sock
     ↓ (mount)
Container: /var/run/docker.sock
     ↓ (Floci uses it)
Lambda execution
```

---

## Quick Reference Card

```bash
# Get socket path
echo "Docker:"   && ls -la /var/run/docker.sock 2>/dev/null || echo "Not found"
echo "Podman:"   && ls -la /run/podman/podman.sock 2>/dev/null || echo "Not found"

# Test socket connection
socat - UNIX-CONNECT:/run/podman/podman.sock

# Check permissions
stat /run/podman/podman.sock | grep Access

# List containers via socket
sudo socat STDIO UNIX-CONNECT:/var/run/docker.sock <<< \
  "GET /v1.41/containers/json HTTP/1.0\r\nHost: localhost\r\n\r\n"
```

---

## Next Steps

1. **Find your socket** using the commands above
2. **Update compose.yml** with the correct socket path
3. **Restart Floci**: `docker compose down && docker compose up -d`
4. **Test**: `bash deploy.sh && bash demo-test.sh`
5. **Verify**: Check Lambda logs and order in DynamoDB

---

## See Also

- [Floci Official Docs](https://floci.io/floci/getting-started/)
- [Podman Troubleshooting](https://podman.io/)
- Your project's `compose.yml`
- Your project's `FLOCI_SERVICES_VERIFICATION.md`
