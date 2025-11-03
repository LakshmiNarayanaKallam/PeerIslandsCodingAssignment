# Terraform Setup and Deployment Guide

This guide provides step-by-step instructions for setting up and deploying the Azure infrastructure using Terraform.

## Prerequisites

- Azure CLI installed and configured
- Terraform >= 1.6.0 installed
- Azure subscription with appropriate permissions

## Initial Setup

### 1. Azure Service Principal Setup

Create a service principal for Terraform authentication:

```bash
# Login to Azure
az login

# Set your subscription
az account set --subscription "your-subscription-id"

# Create service principal
az ad sp create-for-rbac --name "terraform-sp" --role="Contributor" --scopes="/subscriptions/your-subscription-id"
```

Save the output - you'll need it for GitHub Actions secrets.

### 2. Terraform Backend Setup (Recommended)

Create an Azure Storage Account to store Terraform state:

```bash
# Create resource group for Terraform state
az group create --name "rg-terraform-state" --location "East US"

# Create storage account (name must be globally unique)
STORAGE_ACCOUNT_NAME="terraformstate$(uuidgen | tr -d '-' | tr '[:upper:]' '[:lower:]' | cut -c1-8)"
az storage account create \
  --name $STORAGE_ACCOUNT_NAME \
  --resource-group "rg-terraform-state" \
  --location "East US" \
  --sku "Standard_LRS"

# Create storage container
az storage container create \
  --name "terraform-state" \
  --account-name $STORAGE_ACCOUNT_NAME

# Get storage account key
az storage account keys list \
  --resource-group "rg-terraform-state" \
  --account-name $STORAGE_ACCOUNT_NAME \
  --query '[0].value' -o tsv
```

### 3. Configure Terraform Variables

Copy the example variables file and customize it:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` with your values:

```hcl
# Basic configuration
environment  = "dev"
project_name = "peerislands"
location     = "East US"

# Network configuration
vnet_address_space        = ["10.0.0.0/16"]
aks_subnet_address_prefix = "10.0.1.0/24"

# Security configuration
admin_source_ip = "YOUR_PUBLIC_IP/32"  # Replace with your public IP

# AKS configuration
kubernetes_version    = "1.28.3"
node_pool_vm_size    = "Standard_D2s_v3"
node_pool_min_count  = 1
node_pool_max_count  = 3
enable_auto_scaling  = true
enable_monitoring    = true
enable_network_policy = true
```

### 4. Update Backend Configuration

If using remote state, update the backend configuration in `main.tf`:

```hcl
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-terraform-state"
    storage_account_name = "your-storage-account-name"
    container_name       = "terraform-state"
    key                  = "dev.terraform.tfstate"
  }
}
```

## Deployment Steps

### 1. Initialize Terraform

```bash
cd terraform
terraform init
```

If using remote backend:

```bash
terraform init \
  -backend-config="resource_group_name=rg-terraform-state" \
  -backend-config="storage_account_name=your-storage-account-name" \
  -backend-config="container_name=terraform-state" \
  -backend-config="key=dev.terraform.tfstate"
```

### 2. Plan Deployment

```bash
terraform plan -var-file="terraform.tfvars"
```

Review the planned changes carefully before proceeding.

### 3. Apply Infrastructure

```bash
terraform apply -var-file="terraform.tfvars"
```

Type `yes` when prompted to confirm the deployment.

### 4. Verify Deployment

```bash
# Check outputs
terraform output

# Get AKS credentials
az aks get-credentials \
  --resource-group $(terraform output -raw resource_group_name) \
  --name $(terraform output -raw aks_cluster_name)

# Verify cluster connectivity
kubectl cluster-info
kubectl get nodes
```

## Post-Deployment Configuration

### 1. Configure kubectl

```bash
# Get AKS credentials
RESOURCE_GROUP=$(terraform output -raw resource_group_name)
CLUSTER_NAME=$(terraform output -raw aks_cluster_name)

az aks get-credentials --resource-group $RESOURCE_GROUP --name $CLUSTER_NAME
```

### 2. Verify AKS Cluster

```bash
# Check cluster status
kubectl cluster-info

# Check nodes
kubectl get nodes -o wide

# Check system pods
kubectl get pods -n kube-system
```

### 3. Configure Azure Container Registry Access

```bash
# Get ACR name
ACR_NAME=$(terraform output -raw acr_name)

# Test ACR connectivity
az acr login --name $ACR_NAME
```

## Environment-Specific Deployments

### Development Environment

```bash
# Use development-specific variables
terraform workspace new dev
terraform apply -var-file="environments/dev.tfvars"
```

### Production Environment

```bash
# Use production-specific variables
terraform workspace new prod
terraform apply -var-file="environments/prod.tfvars"
```

## Terraform Modules

The infrastructure is organized into reusable modules:

### Networking Module (`modules/networking`)
- Virtual Network and subnets
- Network Security Groups
- Route tables

### AKS Module (`modules/aks`)
- AKS cluster with system and user node pools
- Role assignments for ACR integration
- Azure Monitor integration

### Azure Container Registry Module (`modules/acr`)
- Container registry with security settings
- Network access controls
- Georeplications (for Premium SKU)

### Key Vault Module (`modules/key_vault`)
- Key Vault with access policies
- Sample secrets for application configuration
- Network ACLs for security

## Security Considerations

### Network Security
- Virtual network isolation
- Network Security Groups with minimal required rules
- Private endpoints where applicable

### Access Control
- Azure AD integration for AKS
- RBAC with least privilege principle
- Managed identities for service-to-service communication

### Secrets Management
- Azure Key Vault for sensitive data
- Integration with AKS using CSI drivers
- Proper access policies and auditing

## Troubleshooting

### Common Issues

#### Backend Configuration Issues
```bash
# Reinitialize if backend configuration changes
terraform init -reconfigure
```

#### Resource Conflicts
```bash
# Import existing resources if needed
terraform import azurerm_resource_group.main /subscriptions/sub-id/resourceGroups/rg-name
```

#### Permission Issues
```bash
# Verify Azure login and permissions
az account show
az role assignment list --assignee $(az account show --query user.name -o tsv)
```

### Debugging Commands

```bash
# Enable detailed logging
export TF_LOG=DEBUG
terraform plan

# Check Azure resource status
az group list --query "[?name=='your-resource-group']"
az aks show --resource-group your-rg --name your-aks-name --query provisioningState
```

## Cleanup

To destroy the infrastructure:

```bash
terraform destroy -var-file="terraform.tfvars"
```

**Warning**: This will delete all resources. Make sure you have backups of any important data.

## Best Practices

1. **Use Remote State**: Always use remote state for team collaboration
2. **Pin Versions**: Pin Terraform and provider versions in production
3. **Use Workspaces**: Separate environments with Terraform workspaces
4. **Validate Plans**: Always review `terraform plan` output before applying
5. **Secure Variables**: Use Azure Key Vault for sensitive variables
6. **Tag Resources**: Apply consistent tags for cost tracking and management
7. **Backup State**: Regularly backup your Terraform state files

## Additional Resources

- [Terraform Azure Provider Documentation](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)
- [Azure Kubernetes Service Documentation](https://docs.microsoft.com/en-us/azure/aks/)
- [Terraform Best Practices](https://www.terraform.io/docs/cloud/guides/recommended-practices/)
- [Azure Security Baseline for AKS](https://docs.microsoft.com/en-us/security/benchmark/azure/baselines/aks-security-baseline)