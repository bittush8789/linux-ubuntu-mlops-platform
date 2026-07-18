# Linux Ubuntu MLOps Platform Installation

This repository contains a production-ready, fully automated setup script to bootstrap a complete MLOps platform on **Ubuntu 24.04 LTS**. It installs, configures, and verifies system utilities, container runtimes, Kubernetes clusters, workflow orchestrators, and monitoring stacks.

---

## 🛠️ Platform & Components Overview

The installation script automates the setup of **21 tools and libraries**:

| Category | Component | Description / Role |
| :--- | :--- | :--- |
| **System & VCS** | `Git` | Version control tracking |
| | `Python 3` | Programming runtime environment |
| | `pip` & `virtualenv` | Python package managers |
| **Libraries** | `NumPy`, `Pandas`, `Scikit-Learn` | Core scientific computing and machine learning dependencies |
| **MLOps Tools** | `Jupyter Notebook` | Interactive development and analysis sandbox |
| | `DVC (Data Version Control)` | Version control system for datasets |
| | `MLflow` | Hyperparameter tracking and model registry |
| | `FastAPI` & `Uvicorn` | High-performance ASGI server for model serving |
| **Containers** | `Docker` & `Docker Compose` | Engine and multi-container daemon orchestration |
| **Kubernetes** | `kubectl` | Kubernetes command-line controller |
| | `Minikube` | Single-node local Kubernetes cluster platform |
| | `Helm` | Kubernetes package manager |
| **Services** | `MinIO` | High-performance, S3-compatible local object storage |
| | `Apache Airflow` | Workflow orchestration scheduler |
| | `Prometheus` | Telemetry scraping engine |
| | `Grafana` | Dashboards monitoring throughput and drift |

---

## 🚀 Getting Started

To execute the automated setup script, clone this repository onto your target Ubuntu machine and run:

```bash
# 1. Grant execution permissions to the script
chmod +x install-mlops-platform.sh

# 2. Run the installer (Supports root, sudo, or normal user)
./install-mlops-platform.sh
```

> [!NOTE]
> The script supports execution as a regular user, via `sudo`, or directly as the `root` user. The script dynamically detects the execution environment, configures workspace paths under the respective user's home directory (handling file permission ownership), and launches Minikube with compatibility flags (`--force`) when executed by root.

---

## 📋 Running Services Summary

Once the installation completes, the following services will be active:

| Service | Access URL | Default Credentials |
| :--- | :--- | :--- |
| **Jupyter Notebook** | Run `jupyter notebook` in venv | Token shown in terminal |
| **MinIO Console** | [http://localhost:9001](http://localhost:9001) | User: `admin` / Password: `admin123` |
| **MinIO S3 API** | [http://localhost:9000](http://localhost:9000) | User: `admin` / Password: `admin123` |
| **Prometheus portal**| [http://localhost:9090](http://localhost:9090) | None |
| **Grafana Dashboard**| [http://localhost:3000](http://localhost:3000) | User: `admin` / Password: `admin` |
| **MLflow Server** | Run `mlflow server` in venv | None |
| **Apache Airflow** | Run `airflow standalone` in venv | Shown on initial CLI startup |

---

## 🔍 Post-Installation Verification

The installation script automatically performs checkups. However, you can verify manually using the commands below:

### 1. Python Environment Check
Activate the Python virtual environment and run package checks:
```bash
source ~/mlops-platform/venv/bin/activate
python3 -c "import numpy, pandas, sklearn; print('All imports are healthy!')"
```

### 2. Container Status Check
Ensure the monitoring and object storage containers are healthy:
```bash
docker ps --filter name=mlops
```

### 3. Kubernetes Status Check
Confirm Minikube has completed boot cycles:
```bash
minikube status
kubectl get nodes
```
