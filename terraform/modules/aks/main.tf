# AKS module for Kubernetes cluster

# Get current Azure client configuration
data "azurerm_client_config" "current" {}

# Azure Kubernetes Service Cluster
resource "azurerm_kubernetes_cluster" "main" {
  name                = var.cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = "${var.cluster_name}-dns"
  kubernetes_version  = var.kubernetes_version

  # Default node pool
  default_node_pool {
    name                = "default"
    node_count          = var.node_pool_min_count
    vm_size             = var.node_pool_vm_size
    vnet_subnet_id      = var.subnet_id
    enable_auto_scaling = var.enable_auto_scaling
    min_count           = var.enable_auto_scaling ? var.node_pool_min_count : null
    max_count           = var.enable_auto_scaling ? var.node_pool_max_count : null
    os_disk_size_gb     = 30
    os_disk_type        = "Managed"
    type                = "VirtualMachineScaleSets"
    
    # Node labels
    node_labels = {
      "nodepool-type" = "system"
      "environment"   = var.environment
      "nodepoolos"    = "linux"
    }

    # Node taints for system nodes
    node_taints = []

    upgrade_settings {
      max_surge = "10%"
    }
  }

  # Service Principal or System Assigned Managed Identity
  identity {
    type = "SystemAssigned"
  }

  # Network configuration
  network_profile {
    network_plugin    = "azure"
    network_policy    = var.enable_network_policy ? "azure" : null
    dns_service_ip    = "10.2.0.10"
    service_cidr      = "10.2.0.0/24"
    docker_bridge_cidr = "172.17.0.1/16"
    load_balancer_sku = "standard"
  }

  # Azure Monitor integration
  oms_agent {
    enabled                    = var.enable_monitoring
    log_analytics_workspace_id = var.log_analytics_workspace_id
  }

  # Azure Active Directory integration
  azure_active_directory_role_based_access_control {
    managed            = true
    admin_group_object_ids = var.aad_admin_group_object_ids
  }

  # API server access profile
  api_server_access_profile {
    authorized_ip_ranges = var.api_server_authorized_ip_ranges
  }

  # HTTP application routing (disable in production)
  http_application_routing_enabled = false

  # Key Vault secrets provider
  key_vault_secrets_provider {
    secret_rotation_enabled = true
  }

  # Workload Identity
  workload_identity_enabled = true
  oidc_issuer_enabled       = true

  # Security configurations
  role_based_access_control_enabled = true
  
  # Maintenance window
  maintenance_window {
    allowed {
      day   = "Sunday"
      hours = [2, 3, 4]
    }
  }

  tags = var.tags

  depends_on = [
    azurerm_role_assignment.aks_acr_pull,
    azurerm_role_assignment.aks_network_contributor
  ]
}

# Role assignment for ACR pull access
resource "azurerm_role_assignment" "aks_acr_pull" {
  principal_id                     = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
  role_definition_name             = "AcrPull"
  scope                           = var.acr_id
  skip_service_principal_aad_check = true
}

# Role assignment for network contributor (needed for custom subnet)
resource "azurerm_role_assignment" "aks_network_contributor" {
  principal_id                     = azurerm_kubernetes_cluster.main.identity[0].principal_id
  role_definition_name             = "Network Contributor"
  scope                           = var.subnet_id
  skip_service_principal_aad_check = true
}

# Additional user node pool for application workloads
resource "azurerm_kubernetes_cluster_node_pool" "user" {
  name                  = "user"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.main.id
  vm_size               = var.node_pool_vm_size
  node_count            = var.user_node_pool_min_count
  enable_auto_scaling   = var.enable_auto_scaling
  min_count             = var.enable_auto_scaling ? var.user_node_pool_min_count : null
  max_count             = var.enable_auto_scaling ? var.user_node_pool_max_count : null
  vnet_subnet_id        = var.subnet_id
  mode                  = "User"
  os_disk_size_gb       = 30
  os_disk_type          = "Managed"

  node_labels = {
    "nodepool-type" = "user"
    "environment"   = var.environment
    "nodepoolos"    = "linux"
  }

  upgrade_settings {
    max_surge = "10%"
  }

  tags = var.tags
}