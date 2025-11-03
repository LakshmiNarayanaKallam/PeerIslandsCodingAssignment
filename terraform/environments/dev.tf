# Development environment Terraform configuration

terraform {
  backend "azurerm" {
    # Configure these values based on your Azure Storage Account for state management
    # Uncomment and update the following lines:
    # resource_group_name  = "rg-terraform-state-dev"
    # storage_account_name = "terraformstatedev12345"
    # container_name       = "terraform-state"
    # key                  = "dev/aks-environment.terraform.tfstate"
  }
}

# Development specific variables
locals {
  environment = "dev"
  
  # Development-specific overrides
  dev_overrides = {
    # Smaller node pools for development
    node_pool_min_count = 1
    node_pool_max_count = 2
    
    # Less restrictive network access for development
    admin_source_ip = "0.0.0.0/0"  # In production, restrict this
    
    # Standard SKU for cost optimization
    acr_sku = "Standard"
  }
}