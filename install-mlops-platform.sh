#!/usr/bin/env bash
# ==============================================================================
# Script Name: install-mlops-platform.sh
# Description: Installs, configures, and verifies an end-to-end MLOps platform
#              containing Git, Python3, Docker, Minikube, Helm, Airflow, MinIO,
#              Prometheus, Grafana, and core ML python packages.
# Target OS: Ubuntu 24.04 LTS
# Support: Runs as root, sudo, or normal user.
# ==============================================================================

# Exit immediately if a command exits with a non-zero status
set -eo pipefail

# --- User & Path Detection ---
# Detect whether run directly as root, via sudo, or as a normal user.
# This prevents directory creation or permissions errors in /root.
if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ]; then
    ACTUAL_USER="$SUDO_USER"
else
    ACTUAL_USER="$USER"
fi

# Retrieve home directory of the actual user reliably
ACTUAL_HOME=$(getent passwd "$ACTUAL_USER" | cut -d: -f6)
WORKSPACE_DIR="$ACTUAL_HOME/mlops-platform"

# Crucial: Create workspace directory BEFORE doing any logging or file writes
mkdir -p "$WORKSPACE_DIR"
LOG_FILE="$WORKSPACE_DIR/install.log"
touch "$LOG_FILE"

VENV_DIR="$WORKSPACE_DIR/venv"

# --- Color Codes for Logging ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# --- Logging Functions ---
log_info() {
    echo -e "${BLUE}[INFO] $(date '+%Y-%m-%d %H:%M:%S') - $1${NC}" | tee -a "$LOG_FILE"
}

log_success() {
    echo -e "${GREEN}[SUCCESS] $(date '+%Y-%m-%d %H:%M:%S') - $1${NC}" | tee -a "$LOG_FILE"
}

log_warning() {
    echo -e "${YELLOW}[WARNING] $(date '+%Y-%m-%d %H:%M:%S') - $1${NC}" | tee -a "$LOG_FILE"
}

log_error() {
    echo -e "${RED}[ERROR] $(date '+%Y-%m-%d %H:%M:%S') - $1${NC}" | tee -a "$LOG_FILE"
}

# --- Privilege Drop Runner ---
# Runs a command as the actual normal user if the script is running under sudo/root,
# ensuring files/folders in the home directory have correct user ownership.
run_as_user() {
    local cmd="$1"
    if [ "$ACTUAL_USER" = "root" ]; then
        eval "$cmd"
    else
        sudo -u "$ACTUAL_USER" env PATH="$PATH" HOME="$ACTUAL_HOME" sh -c "$cmd"
    fi
}

log_info "=== Starting Linux Ubuntu MLOps Platform Installation ==="
log_info "Running as Actual User: $ACTUAL_USER"
log_info "Target Home:            $ACTUAL_HOME"
log_info "Workspace:              $WORKSPACE_DIR"

# --- Step 0: Prerequisite Validation ---
log_info "Step 0: Validating system prerequisites..."

# Verify internet connectivity
if ! curl -s --connect-timeout 5 https://www.google.com &>/dev/null; then
    log_error "No internet connection detected. Please verify your network and try again."
    exit 1
fi
log_success "Internet connection verified."

# Verify OS compatibility
if [ -f /etc/os-release ]; then
    OS_NAME=$(grep -oP '(?<=^NAME=").*(?=")' /etc/os-release || echo "Unknown")
    OS_VERSION=$(grep -oP '(?<=^VERSION_ID=").*(?=")' /etc/os-release || echo "Unknown")
    log_info "Detected OS: $OS_NAME (Version: $OS_VERSION)"
else
    log_warning "Could not verify OS version. Proceeding blindly..."
fi

# Verify system memory (Minikube requires substantial memory)
TOTAL_MEM_GB=$(free -g | awk '/^Mem:/{print $2}')
if [ "$TOTAL_MEM_GB" -lt 4 ]; then
    log_warning "System has only ${TOTAL_MEM_GB}GB of RAM. Minikube requires at least 4GB (8GB recommended) to run smoothly."
else
    log_success "System memory verified (${TOTAL_MEM_GB}GB RAM)."
fi

# --- Helper function for apt packages installation (Idempotent) ---
install_apt_package() {
    local pkg_name=$1
    if dpkg -s "$pkg_name" &>/dev/null; then
        log_info "Package '$pkg_name' is already installed. Skipping."
    else
        log_info "Installing package '$pkg_name'..."
        sudo apt-get install -y "$pkg_name" >> "$LOG_FILE" 2>&1
        log_success "Package '$pkg_name' installed successfully."
    fi
}

# --- Step 1: Update System Repositories ---
log_info "Step 1: Updating system packages repositories..."
sudo apt-get update -y >> "$LOG_FILE" 2>&1
install_apt_package "curl"
install_apt_package "wget"
install_apt_package "ca-certificates"
install_apt_package "gnupg"
install_apt_package "software-properties-common"
install_apt_package "apt-transport-https"

# --- Step 2: Install Git ---
log_info "Step 2: Configuring Git..."
install_apt_package "git"

# --- Step 3: Install Python 3, pip, and venv ---
log_info "Step 3: Installing Python 3 runtime and environment utilities..."
install_apt_package "python3"
install_apt_package "python3-pip"
install_apt_package "python3-venv"
install_apt_package "build-essential"

# --- Step 4: Configure Python Virtual Environment & Packages ---
log_info "Step 4: Setting up Python virtual environment..."
if [ ! -d "$VENV_DIR" ]; then
    # Run venv creation as actual user to preserve user ownership
    run_as_user "python3 -m venv $VENV_DIR" >> "$LOG_FILE" 2>&1
    log_success "Virtual environment created at $VENV_DIR"
else
    log_info "Virtual environment already exists. Skipping creation."
fi

log_info "Activating Python virtual environment and upgrading pip..."
run_as_user "$VENV_DIR/bin/pip install --upgrade pip" >> "$LOG_FILE" 2>&1

log_info "Installing MLOps and Machine Learning python packages..."
run_as_user "$VENV_DIR/bin/pip install \
    numpy \
    pandas \
    scikit-learn \
    jupyter \
    dvc[s3] \
    mlflow \
    fastapi \
    uvicorn \
    apache-airflow" >> "$LOG_FILE" 2>&1
log_success "Python packages installed successfully."

# --- Step 5: Install Docker Engine ---
log_info "Step 5: Installing Docker Engine..."
if ! command -v docker &>/dev/null; then
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg --yes
    sudo chmod a+r /etc/apt/keyrings/docker.gpg

    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
      sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

    sudo apt-get update -y >> "$LOG_FILE" 2>&1
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin >> "$LOG_FILE" 2>&1
    log_success "Docker Engine installed successfully."
else
    log_info "Docker is already installed. Skipping installation."
fi

# Ensure docker daemon is enabled and running
sudo systemctl enable docker >> "$LOG_FILE" 2>&1
sudo systemctl start docker >> "$LOG_FILE" 2>&1

# Configure Docker to run without sudo for the current user (Idempotent)
if [ "$ACTUAL_USER" != "root" ]; then
    if ! groups "$ACTUAL_USER" | grep -q "\bdocker\b"; then
        log_info "Adding user '$ACTUAL_USER' to the docker group..."
        sudo usermod -aG docker "$ACTUAL_USER"
        log_warning "User added to 'docker' group. Commands will run using group shells."
    else
        log_info "User '$ACTUAL_USER' is already in the docker group."
    fi
fi

# --- Step 6: Install kubectl ---
log_info "Step 6: Installing kubectl..."
if ! command -v kubectl &>/dev/null; then
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.30/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg --yes
    sudo chmod 644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg
    echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.30/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list
    sudo apt-get update -y >> "$LOG_FILE" 2>&1
    sudo apt-get install -y kubectl >> "$LOG_FILE" 2>&1
    log_success "kubectl installed successfully."
else
    log_info "kubectl is already installed. Skipping."
fi

# --- Step 7: Install Minikube ---
log_info "Step 7: Installing Minikube..."
if ! command -v minikube &>/dev/null; then
    curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
    sudo install minikube-linux-amd64 /usr/local/bin/minikube
    rm minikube-linux-amd64
    log_success "Minikube binaries installed successfully."
else
    log_info "Minikube is already installed. Skipping."
fi

# --- Step 8: Install Helm ---
log_info "Step 8: Installing Helm..."
if ! command -v helm &>/dev/null; then
    curl https://baltocdn.com/helm/signing.asc | gpg --dearmor | sudo tee /usr/share/keyrings/helm.gpg > /dev/null
    sudo chmod 644 /usr/share/keyrings/helm.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/helm.gpg] https://baltocdn.com/helm/stable/debian/ all main" | sudo tee /etc/apt/sources.list.d/helm-stable-debian.list
    sudo apt-get update -y >> "$LOG_FILE" 2>&1
    sudo apt-get install -y helm >> "$LOG_FILE" 2>&1
    log_success "Helm installed successfully."
else
    log_info "Helm is already installed. Skipping."
fi

# --- Step 9: Launch docker-compose environment (MinIO, Prometheus, Grafana) ---
log_info "Step 9: Deploying MinIO, Prometheus, and Grafana..."

# Write local Prometheus configuration
mkdir -p "$WORKSPACE_DIR/prometheus"
cat << 'EOF' > "$WORKSPACE_DIR/prometheus/prometheus.yml"
global:
  scrape_interval: 15s
scrape_configs:
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']
EOF

# Write Docker Compose configuration
cat << 'EOF' > "$WORKSPACE_DIR/docker-compose.yml"
version: '3.8'

services:
  minio:
    image: minio/minio:RELEASE.2024-03-03T20-29-49Z
    container_name: mlops-minio
    ports:
      - "9000:9000"
      - "9001:9001"
    environment:
      MINIO_ROOT_USER: admin
      MINIO_ROOT_PASSWORD: admin123
    command: server /data --console-address ":9001"
    restart: unless-stopped

  prometheus:
    image: prom/prometheus:v2.50.1
    container_name: mlops-prometheus
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus:/etc/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
    restart: unless-stopped

  grafana:
    image: grafana/grafana:10.4.0
    container_name: mlops-grafana
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin
    restart: unless-stopped
EOF

# Fix permissions of the workspace directory before running Docker Compose
sudo chown -R "$ACTUAL_USER":"$(id -gn "$ACTUAL_USER")" "$WORKSPACE_DIR" || true

# Execute docker compose
log_info "Starting containers..."
if [ "$ACTUAL_USER" = "root" ]; then
    docker compose -f "$WORKSPACE_DIR/docker-compose.yml" up -d >> "$LOG_FILE" 2>&1
else
    # Run under group shell context to preserve access even if docker group membership was just added
    sg docker -c "docker compose -f $WORKSPACE_DIR/docker-compose.yml up -d" >> "$LOG_FILE" 2>&1
fi
log_success "Docker containers (MinIO, Prometheus, Grafana) started successfully."

# --- Step 10: Start Minikube using Docker driver ---
log_info "Step 10: Launching Minikube Kubernetes cluster..."

# Minikube requires different flags/runners based on root status
if [ "$ACTUAL_USER" = "root" ]; then
    if minikube status &>/dev/null; then
        log_info "Minikube is already running as root."
    else
        # Force minikube start if executing directly as root user
        minikube start --driver=docker --force >> "$LOG_FILE" 2>&1
        log_success "Minikube cluster started as root."
    fi
else
    # Execute under normal user context
    if run_as_user "sg docker -c 'minikube status'" &>/dev/null; then
        log_info "Minikube cluster is already running."
    else
        run_as_user "sg docker -c 'minikube start --driver=docker'" >> "$LOG_FILE" 2>&1
        log_success "Minikube cluster started successfully."
    fi
fi

# --- Step 11: Verification Subsystem ---
log_info "Step 11: Executing system verification..."

# Set paths for venv binaries
export PATH="$VENV_DIR/bin:$PATH"

# Setup verification arrays
declare -A binaries=(
    ["git"]="git --version"
    ["python3"]="python3 --version"
    ["pip"]="pip --version"
    ["jupyter"]="jupyter --version"
    ["dvc"]="dvc --version"
    ["mlflow"]="mlflow --version"
    ["fastapi"]="fastapi --help"
    ["uvicorn"]="uvicorn --version"
    ["kubectl"]="kubectl version --client"
    ["minikube"]="minikube version"
    ["helm"]="helm version"
    ["airflow"]="airflow version"
)

errors=0

for binary in "${!binaries[@]}"; do
    if command -v "$binary" &>/dev/null; then
        version_output=$(${binaries[$binary]} 2>&1 | head -n 1)
        log_success "Verification passed: $binary ($version_output)"
    else
        log_error "Verification failed: $binary is not accessible in path."
        errors=$((errors + 1))
    fi
done

# Verify python import packages
log_info "Verifying Python package imports..."
if python3 -c "import numpy; import pandas; import sklearn; print('Imports OK')" &>/dev/null; then
    log_success "NumPy, Pandas, and Scikit-Learn imports verified successfully."
else
    log_error "Failed to import python modules."
    errors=$((errors + 1))
fi

# Verify container runtime
log_info "Verifying Docker container services..."
containers=("mlops-minio" "mlops-prometheus" "mlops-grafana")
for container in "${containers[@]}"; do
    if [ "$ACTUAL_USER" = "root" ]; then
        CONTAINER_RUNNING=$(docker ps --filter name="$container" -q)
    else
        CONTAINER_RUNNING=$(sg docker -c "docker ps --filter name=$container -q")
    fi
    
    if [ -n "$CONTAINER_RUNNING" ]; then
        log_success "Container verified running: $container"
    else
        log_error "Container is not running: $container"
        errors=$((errors + 1))
    fi
done

# Adjust final ownership to match normal user
sudo chown -R "$ACTUAL_USER":"$(id -gn "$ACTUAL_USER")" "$WORKSPACE_DIR" || true

# Verification results output
if [ $errors -eq 0 ]; then
    log_success "All verifications succeeded! Platform is completely online."
else
    log_warning "Installation completed with ($errors) verification warnings. Check $LOG_FILE."
fi

# --- Step 12: Generate Access & Version Summary ---
echo ""
echo "================================================================="
echo "               MLOPS PLATFORM SETUP SUMMARY                      "
echo "================================================================="
echo "Workspace:           $WORKSPACE_DIR"
echo "Virtual Environment: $VENV_DIR"
echo "Log File:            $LOG_FILE"
echo ""
echo "Active Component Access URLs:"
echo "-----------------------------------------------------------------"
echo "1. Jupyter Notebook:   Run 'jupyter notebook --notebook-dir=$WORKSPACE_DIR'"
echo "2. MinIO Console:      http://localhost:9001 (User: admin / Pass: admin123)"
echo "3. MinIO S3 Endpoint:  http://localhost:9000"
echo "4. Prometheus Portal:  http://localhost:9090"
echo "5. Grafana Dashboard:  http://localhost:3000 (User: admin / Pass: admin)"
echo "6. MLflow UI:          Run 'mlflow server' inside virtualenv"
echo "7. Apache Airflow:     Run 'airflow standalone' inside virtualenv"
echo "================================================================="
echo "Note: If docker permission errors occur, restart your terminal session."
echo "================================================================="
