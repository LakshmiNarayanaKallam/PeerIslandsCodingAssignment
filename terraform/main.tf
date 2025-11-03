# Main Terraform configuration for AKS deployment
terraform {
  required_version = ">= 1.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 2.45"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.4"
    }
  }

  # Backend configuration for remote state
  backend "azurerm" {
    # Configure these values based on your Azure Storage Account
    # resource_group_name  = "rg-terraform-state"
    # storage_account_name = "terraformstateXXXXX"
    # container_name       = "terraform-state"
    # key                  = "aks-environment.terraform.tfstate"
  }
}

# Configure the Azure Provider
provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true
    }
  }
}

# Data sources
data "azurerm_client_config" "current" {}

# Generate random suffix for unique resource names
resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
}

# Local values for common tags and naming
locals {
  environment = var.environment
  project     = var.project_name
  
  common_tags = {
    Environment = local.environment
    Project     = local.project
    ManagedBy   = "Terraform"
    CreatedBy   = "DevOps"
    Purpose     = "AKS-Microservices"
  }

  resource_prefix = "${local.project}-${local.environment}"
}

# Resource Group
resource "azurerm_resource_group" "main" {
  name     = "${local.resource_prefix}-rg"
  location = var.location
  tags     = local.common_tags
}

# Network Security Group for AKS
resource "azurerm_network_security_group" "aks" {
  name                = "${local.resource_prefix}-aks-nsg"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags

  # Allow HTTPS
  security_rule {
    name                       = "AllowHTTPS"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  # Allow HTTP (for load balancer health checks)
  security_rule {
    name                       = "AllowHTTP"
    priority                   = 1002
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  # Allow SSH (restricted to specific IPs in production)
  security_rule {
    name                       = "AllowSSH"
    priority                   = 1003
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.admin_source_ip
    destination_address_prefix = "*"
  }
}

# Virtual Network for AKS
module "networking" {
  source = "./modules/networking"
  
  resource_group_name     = azurerm_resource_group.main.name
  location               = azurerm_resource_group.main.location
  vnet_name              = "${local.resource_prefix}-vnet"
  vnet_address_space     = var.vnet_address_space
  aks_subnet_name        = "${local.resource_prefix}-aks-subnet"
  aks_subnet_address_prefix = var.aks_subnet_address_prefix
  security_group_id      = azurerm_network_security_group.aks.id
  tags                   = local.common_tags
}

# Azure Key Vault for secrets management
module "key_vault" {
  source = "./modules/key_vault"
  
  resource_group_name = azurerm_resource_group.main.name
  location           = azurerm_resource_group.main.location
  key_vault_name     = "${local.resource_prefix}-kv-${random_string.suffix.result}"
  tenant_id          = data.azurerm_client_config.current.tenant_id
  object_id          = data.azurerm_client_config.current.object_id
  tags               = local.common_tags
}

# Azure Container Registry
module "acr" {
  source = "./modules/acr"
  
  resource_group_name = azurerm_resource_group.main.name
  location           = azurerm_resource_group.main.location
  acr_name           = "${replace(local.resource_prefix, "-", "")}acr${random_string.suffix.result}"
  tags               = local.common_tags
}

# AKS Cluster
module "aks" {
  source = "./modules/aks"
  
  resource_group_name     = azurerm_resource_group.main.name
  location               = azurerm_resource_group.main.location
  cluster_name           = "${local.resource_prefix}-aks"
  kubernetes_version     = var.kubernetes_version
  subnet_id              = module.networking.aks_subnet_id
  node_pool_vm_size      = var.node_pool_vm_size
  node_pool_min_count    = var.node_pool_min_count
  node_pool_max_count    = var.node_pool_max_count
  acr_id                 = module.acr.acr_id
  key_vault_id           = module.key_vault.key_vault_id
  tags                   = local.common_tags
}

# Azure Monitor Log Analytics Workspace
resource "azurerm_log_analytics_workspace" "main" {
  name                = "${local.resource_prefix}-law"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.common_tags
}

# Container Insights solution
resource "azurerm_log_analytics_solution" "container_insights" {
  solution_name         = "ContainerInsights"
  location              = azurerm_resource_group.main.location
  resource_group_name   = azurerm_resource_group.main.name
  workspace_resource_id = azurerm_log_analytics_workspace.main.id
  workspace_name        = azurerm_log_analytics_workspace.main.name

  plan {
    publisher = "Microsoft"
    product   = "OMSGallery/ContainerInsights"
  }

  tags = local.common_tags
}