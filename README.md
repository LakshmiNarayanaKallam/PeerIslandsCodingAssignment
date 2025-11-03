# PeerIslands Microservice - Azure Kubernetes Service Deployment

![PeerIslands Logo](https://via.placeholder.com/300x100/0066cc/ffffff?text=PeerIslands)

[![CI/CD Pipeline](https://github.com/your-org/PeerIslandsCodingAssignment/workflows/CI/CD%20Pipeline/badge.svg)](https://github.com/your-org/PeerIslandsCodingAssignment/actions)
[![Infrastructure](https://github.com/your-org/PeerIslandsCodingAssignment/workflows/Infrastructure%20Deployment/badge.svg)](https://github.com/your-org/PeerIslandsCodingAssignment/actions)
[![Security](https://img.shields.io/badge/security-scanned-green.svg)](./docs/security-scan-results.md)

## 📋 Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Deployment Guide](#deployment-guide)
- [Monitoring & Observability](#monitoring--observability)
- [Security](#security)
- [CI/CD Pipeline](#cicd-pipeline)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)

## 🎯 Overview

This project demonstrates a production-ready deployment of a microservice-based application on Azure Kubernetes Service (AKS). It includes:

- **Infrastructure as Code** using Terraform with security best practices
- **Microservice application** built with Node.js and containerized with Docker
- **Comprehensive monitoring** with Prometheus and Grafana
- **Security scanning** integrated into CI/CD pipeline using Checkov and Terrascan
- **Automated deployment** using GitHub Actions
- **Daily performance reporting** from Grafana dashboards

### 🏗️ Technology Stack

- **Cloud Provider**: Microsoft Azure
- **Container Orchestration**: Azure Kubernetes Service (AKS)
- **Infrastructure**: Terraform
- **Application**: Node.js, Express.js
- **Monitoring**: Prometheus, Grafana, AlertManager
- **CI/CD**: GitHub Actions
- **Security**: Checkov, Terrascan, Trivy
- **Container Registry**: Azure Container Registry (ACR)

## 🏛️ Architecture

```mermaid
graph TB
    subgraph "Azure Cloud"
        subgraph "Resource Group"
            subgraph "Virtual Network"
                subgraph "AKS Cluster"
                    APP[PeerIslands Microservice]
                    PROM[Prometheus]
                    GRAF[Grafana]
                    ALERT[AlertManager]
                end
            end
            ACR[Azure Container Registry]
            KV[Azure Key Vault]
            LA[Log Analytics]
        end
    end
    
    subgraph "CI/CD Pipeline"
        GH[GitHub Actions]
        SEC[Security Scanning]
        BUILD[Build & Test]
        DEPLOY[Deploy to AKS]
    end
    
    subgraph "Monitoring"
        DASH[Grafana Dashboards]
        ALERTS[Alert Rules]
        REPORTS[Daily Reports]
    end
    
    GH --> SEC
    SEC --> BUILD
    BUILD --> ACR
    BUILD --> DEPLOY
    DEPLOY --> APP
    APP --> PROM
    PROM --> GRAF
    GRAF --> DASH
    PROM --> ALERT
    ALERT --> ALERTS
    GRAF --> REPORTS
```

### 🔧 Key Features

- **High Availability**: Multi-zone AKS deployment with auto-scaling
- **Security**: Network policies, RBAC, secrets management
- **Monitoring**: Real-time metrics, alerting, and performance dashboards
- **Observability**: Structured logging and distributed tracing ready
- **Automation**: Infrastructure and application deployment automation
- **Compliance**: Security scanning and policy enforcement

## 📋 Prerequisites

Before getting started, ensure you have the following tools installed and configured:

### Required Tools

| Tool | Version | Purpose |
|------|---------|---------|
| [Azure CLI](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli) | ≥ 2.50.0 | Azure resource management |
| [Terraform](https://www.terraform.io/downloads.html) | ≥ 1.6.0 | Infrastructure as Code |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | ≥ 1.28.0 | Kubernetes management |
| [Helm](https://helm.sh/docs/intro/install/) | ≥ 3.12.0 | Kubernetes package management |
| [Docker](https://docs.docker.com/get-docker/) | ≥ 20.10.0 | Container management |
| [Node.js](https://nodejs.org/) | ≥ 18.0.0 | Application development |

### Azure Subscription

You'll need:
- An active Azure subscription
- Contributor or Owner role on the subscription
- Resource quota for:
  - Virtual machines (for AKS nodes)
  - Storage accounts
  - Load balancers
  - Public IPs

### GitHub Repository Setup

1. Fork this repository
2. Set up the following GitHub secrets:
   - `AZURE_CREDENTIALS`: Service principal credentials
   - `ACR_USERNAME`: Azure Container Registry username
   - `ACR_PASSWORD`: Azure Container Registry password

## 🚀 Quick Start

### 1. Clone the Repository

```bash
git clone https://github.com/your-org/PeerIslandsCodingAssignment.git
cd PeerIslandsCodingAssignment
```

### 2. Azure Login and Setup

```bash
# Login to Azure
az login

# Set your subscription
az account set --subscription "your-subscription-id"

# Create service principal for Terraform
az ad sp create-for-rbac --name "terraform-sp" --role="Contributor" --scopes="/subscriptions/your-subscription-id"
```

### 3. Configure Terraform Backend (Optional but Recommended)

```bash
# Create storage account for Terraform state
az group create --name "rg-terraform-state" --location "East US"
az storage account create --name "terraformstate$(uuidgen | tr -d '-' | tr '[:upper:]' '[:lower:]' | cut -c1-8)" --resource-group "rg-terraform-state" --location "East US" --sku "Standard_LRS"
az storage container create --name "terraform-state" --account-name "your-storage-account-name"
```

### 4. Deploy Infrastructure

```bash
cd terraform

# Copy and customize variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values

# Initialize Terraform
terraform init

# Plan deployment
terraform plan

# Apply infrastructure
terraform apply
```

### 5. Deploy Application

```bash
# Get AKS credentials
az aks get-credentials --resource-group $(terraform output -raw resource_group_name) --name $(terraform output -raw aks_cluster_name)

# Deploy application
kubectl apply -f ../k8s/
```

### 6. Install Monitoring

```bash
cd ../scripts

# For Linux/macOS
chmod +x install-monitoring.sh
./install-monitoring.sh

# For Windows
.\install-monitoring.ps1
```

## 📖 Deployment Guide

### Infrastructure Deployment

The infrastructure is deployed using Terraform with the following components:

#### 1. Network Infrastructure
- Virtual Network with dedicated subnets
- Network Security Groups with security rules
- Route tables for traffic control

#### 2. AKS Cluster
- Production-ready AKS cluster with system and user node pools
- Azure CNI networking with network policies
- Integration with Azure Container Registry
- Azure Active Directory integration

#### 3. Supporting Services
- Azure Container Registry for container images
- Azure Key Vault for secrets management
- Log Analytics workspace for monitoring

#### 4. Security Configuration
- Role-based access control (RBAC)
- Network policies for pod-to-pod communication
- Azure Policy integration
- Managed identities for secure access

### Application Deployment

The microservice application includes:

#### 1. Node.js Application
- Express.js web server with health checks
- Prometheus metrics integration
- Structured logging with Winston
- Security middleware (Helmet, CORS, rate limiting)

#### 2. Kubernetes Resources
- Deployment with rolling updates
- Service for internal communication
- Ingress for external access
- ConfigMaps and Secrets for configuration
- Horizontal Pod Autoscaler (HPA)
- Pod Disruption Budget (PDB)

#### 3. Monitoring Integration
- ServiceMonitor for Prometheus scraping
- Custom alert rules
- Network policies for monitoring access

## 📊 Monitoring & Observability

### Prometheus Metrics

The application exposes the following metrics:

| Metric | Type | Description |
|--------|------|-------------|
| `http_requests_total` | Counter | Total HTTP requests by method, route, and status |
| `http_request_duration_seconds` | Histogram | Request duration in seconds |
| `active_connections` | Gauge | Number of active connections |
| `nodejs_*` | Various | Node.js runtime metrics |

### Grafana Dashboards

Pre-configured dashboards include:

1. **PeerIslands Application Dashboard**
   - Request rate and response times
   - Error rates and status codes
   - Resource utilization (CPU, memory)
   - Active connections and health status

2. **Kubernetes Cluster Overview**
   - Cluster resource utilization
   - Node status and capacity
   - Pod distribution and health

3. **Infrastructure Monitoring**
   - Network traffic and latency
   - Storage utilization
   - Azure resource metrics

### Alerting Rules

Critical alerts configured:

- **Application Down**: Triggers when service is unavailable for 5+ minutes
- **High Error Rate**: Triggers when 5xx error rate exceeds 10%
- **High Response Time**: Triggers when 95th percentile exceeds 1 second
- **Resource Exhaustion**: Triggers on high CPU/memory usage
- **Pod Restart Loop**: Triggers on frequent pod restarts

### Accessing Monitoring Tools

```bash
# Port-forward to Grafana
kubectl port-forward -n monitoring svc/kube-prometheus-stack-grafana 3000:80

# Port-forward to Prometheus
kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090

# Port-forward to AlertManager
kubectl port-forward -n monitoring svc/kube-prometheus-stack-alertmanager 9093:9093
```

Access URLs:
- **Grafana**: http://localhost:3000 (admin/admin123!)
- **Prometheus**: http://localhost:9090
- **AlertManager**: http://localhost:9093

## 🔒 Security

### Infrastructure Security

#### Network Security
- Virtual network isolation with subnets
- Network Security Groups (NSGs) with minimal required rules
- Network policies for pod-to-pod communication
- Private endpoints for Azure services (where applicable)

#### Identity and Access Management
- Azure Active Directory integration for AKS
- Managed identities for secure service-to-service communication
- Role-based access control (RBAC) with least privilege principle
- Service accounts with minimal permissions

#### Data Protection
- Azure Key Vault integration for secrets management
- Encryption at rest for all storage
- TLS encryption for all communications
- Secrets mounted as volumes (not environment variables)

### Application Security

#### Container Security
- Non-root user in container images
- Read-only root filesystem
- Security contexts with dropped capabilities
- Resource limits and requests

#### Runtime Security
- Security middleware (Helmet.js)
- Input validation and sanitization
- Rate limiting and request size limits
- CORS configuration
- Security headers enforcement

### Security Scanning

The CI/CD pipeline includes comprehensive security scanning:

#### Static Analysis
- **Checkov**: Terraform and Kubernetes manifest scanning
- **Terrascan**: Infrastructure security policy enforcement
- **ESLint**: Code quality and security rules

#### Container Scanning
- **Trivy**: Vulnerability scanning for container images
- **Docker Scout**: Security best practices validation

#### Dependency Scanning
- **npm audit**: Node.js dependency vulnerability scanning
- **GitHub Dependabot**: Automated dependency updates

### Security Scan Results

Security scan results are automatically uploaded to GitHub Security tab as SARIF files. Critical and high-severity findings block deployment.

To run security scans locally:

```bash
# Linux/macOS
./scripts/security-scan.sh

# Windows
.\scripts\security-scan.ps1
```

## ⚙️ CI/CD Pipeline

### Pipeline Overview

The GitHub Actions workflow includes:

1. **Security & Code Quality**
   - ESLint code analysis
   - Dependency vulnerability scanning
   - Infrastructure security scanning (Checkov, Terrascan)
   - Container image vulnerability scanning (Trivy)

2. **Testing**
   - Unit tests with coverage reporting
   - Integration tests
   - Code coverage upload to Codecov

3. **Build & Push**
   - Multi-stage Docker build with caching
   - Image tagging and metadata
   - Push to Azure Container Registry
   - Image vulnerability scanning

4. **Deploy**
   - AKS credential setup
   - Kubernetes manifest deployment
   - Rolling update with health checks
   - Smoke tests validation

### Workflow Triggers

| Trigger | Action |
|---------|--------|
| Push to `main` | Full CI/CD pipeline |
| Pull Request | Security scanning and testing only |
| Manual dispatch | Configurable deployment target |
| Schedule | Daily security scans |

### Environment Configuration

The pipeline supports multiple environments:

- **Development**: Automated deployment from `develop` branch
- **Staging**: Manual approval required
- **Production**: Manual approval with additional validations

### Pipeline Secrets

Configure these secrets in your GitHub repository:

```bash
# Azure service principal (JSON format)
AZURE_CREDENTIALS: {
  "clientId": "...",
  "clientSecret": "...",
  "subscriptionId": "...",
  "tenantId": "..."
}

# Azure Container Registry credentials
ACR_USERNAME: "..."
ACR_PASSWORD: "..."
```

### Pipeline Variables

Configure these variables in your GitHub repository:

```bash
ACR_LOGIN_SERVER: "yourregistry.azurecr.io"
AZURE_RESOURCE_GROUP: "your-resource-group"
AKS_CLUSTER_NAME: "your-aks-cluster"
AZURE_LOCATION: "East US"
TF_STATE_RESOURCE_GROUP: "rg-terraform-state"
TF_STATE_STORAGE_ACCOUNT: "terraformstateXXXXX"
TF_STATE_CONTAINER: "terraform-state"
ADMIN_SOURCE_IP: "your.public.ip.address/32"
```

## 🔧 Troubleshooting

### Common Issues

#### Terraform Issues

**Issue**: "Backend configuration changed"
```bash
# Solution: Reinitialize Terraform
terraform init -reconfigure
```

**Issue**: "Resource already exists"
```bash
# Solution: Import existing resource
terraform import azurerm_resource_group.example /subscriptions/subscription-id/resourceGroups/resource-group-name
```

#### AKS Issues

**Issue**: "Unable to connect to AKS cluster"
```bash
# Solution: Refresh credentials
az aks get-credentials --resource-group <rg-name> --name <aks-name> --overwrite-existing
```

**Issue**: "Pod stuck in Pending state"
```bash
# Check node resources
kubectl describe nodes
kubectl top nodes

# Check pod events
kubectl describe pod <pod-name> -n <namespace>
```

#### Application Issues

**Issue**: "Application health check failing"
```bash
# Check application logs
kubectl logs -l app.kubernetes.io/name=peerislands -n peerislands

# Check service endpoints
kubectl get endpoints -n peerislands
```

**Issue**: "Metrics not appearing in Grafana"
```bash
# Check ServiceMonitor
kubectl get servicemonitor -n peerislands

# Check Prometheus targets
kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090
# Navigate to http://localhost:9090/targets
```

### Debug Commands

```bash
# Check cluster status
kubectl cluster-info
kubectl get nodes -o wide

# Check application status
kubectl get all -n peerislands
kubectl describe deployment peerislands-microservice -n peerislands

# Check monitoring status
kubectl get all -n monitoring
kubectl logs -l app.kubernetes.io/name=prometheus -n monitoring

# Check resource usage
kubectl top nodes
kubectl top pods -n peerislands
```

### Log Collection

```bash
# Collect all logs for troubleshooting
kubectl logs -l app.kubernetes.io/name=peerislands -n peerislands --previous > app-logs.txt
kubectl describe pods -n peerislands > pod-descriptions.txt
kubectl get events -n peerislands --sort-by='.lastTimestamp' > events.txt
```

## 🤝 Contributing

We welcome contributions! Please see our [Contributing Guide](./docs/CONTRIBUTING.md) for details.

### Development Setup

1. Fork the repository
2. Clone your fork
3. Create a feature branch
4. Make your changes
5. Add tests for new functionality
6. Run the test suite
7. Submit a pull request

### Code Standards

- Follow the existing code style
- Add comprehensive tests
- Update documentation
- Ensure security scans pass
- Add appropriate logging

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 📞 Support

For support and questions:

- Create an issue in this repository
- Check the [troubleshooting guide](#troubleshooting)
- Review the [documentation](./docs/)

## 🙏 Acknowledgments

- Azure Kubernetes Service team for excellent documentation
- Prometheus and Grafana communities for monitoring tools
- HashiCorp for Terraform
- The open-source community for security tools

---

**Built with ❤️ by the PeerIslands DevOps Team**