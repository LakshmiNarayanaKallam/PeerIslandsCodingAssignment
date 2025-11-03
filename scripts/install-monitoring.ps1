# PowerShell script to install monitoring stack on Windows
# Script to install and configure monitoring stack (Prometheus + Grafana) on AKS

param(
    [switch]$CheckPrerequisites = $false,
    [string]$Namespace = "monitoring",
    [string]$ReleaseName = "kube-prometheus-stack"
)

# Set error action preference
$ErrorActionPreference = "Stop"

Write-Host "🔧 Installing Monitoring Stack on AKS..." -ForegroundColor Cyan

# Configuration
$HelmRepoName = "prometheus-community"
$HelmRepoUrl = "https://prometheus-community.github.io/helm-charts"
$ChartName = "kube-prometheus-stack"

# Function to check if command exists
function Test-Command {
    param($CommandName)
    return Get-Command $CommandName -ErrorAction SilentlyContinue
}

# Check prerequisites
Write-Host "Checking prerequisites..." -ForegroundColor Blue

if (!(Test-Command "kubectl")) {
    Write-Host "Error: kubectl is not installed" -ForegroundColor Red
    exit 1
}

if (!(Test-Command "helm")) {
    Write-Host "Error: helm is not installed" -ForegroundColor Red
    exit 1
}

# Check if connected to AKS cluster
try {
    kubectl cluster-info | Out-Null
    Write-Host "✅ Connected to Kubernetes cluster" -ForegroundColor Green
}
catch {
    Write-Host "Error: Not connected to Kubernetes cluster" -ForegroundColor Red
    Write-Host "Please run: az aks get-credentials --resource-group <RG_NAME> --name <AKS_NAME>" -ForegroundColor Yellow
    exit 1
}

Write-Host "✅ Prerequisites check passed" -ForegroundColor Green

# Create monitoring namespace
Write-Host "Creating monitoring namespace..." -ForegroundColor Blue
try {
    kubectl create namespace $Namespace --dry-run=client -o yaml | kubectl apply -f -
    Write-Host "✅ Namespace created/updated" -ForegroundColor Green
}
catch {
    Write-Host "Warning: Could not create namespace, it may already exist" -ForegroundColor Yellow
}

# Add Helm repository
Write-Host "Adding Helm repository..." -ForegroundColor Blue
helm repo add $HelmRepoName $HelmRepoUrl
helm repo update

# Install kube-prometheus-stack
Write-Host "Installing kube-prometheus-stack..." -ForegroundColor Blue
$helmArgs = @(
    "upgrade", "--install", $ReleaseName, "$HelmRepoName/$ChartName",
    "--namespace", $Namespace,
    "--values", "./prometheus-values.yaml",
    "--wait",
    "--timeout", "600s"
)

& helm @helmArgs

# Wait for pods to be ready
Write-Host "Waiting for monitoring pods to be ready..." -ForegroundColor Blue

Write-Host "Waiting for Prometheus..." -ForegroundColor Yellow
kubectl wait --for=condition=ready pod -l "app.kubernetes.io/name=prometheus" -n $Namespace --timeout=300s

Write-Host "Waiting for Grafana..." -ForegroundColor Yellow  
kubectl wait --for=condition=ready pod -l "app.kubernetes.io/name=grafana" -n $Namespace --timeout=300s

Write-Host "Waiting for Alertmanager..." -ForegroundColor Yellow
kubectl wait --for=condition=ready pod -l "app.kubernetes.io/name=alertmanager" -n $Namespace --timeout=300s

# Get service information
Write-Host "Getting service information..." -ForegroundColor Blue
Write-Host ""
Write-Host "📊 Monitoring Stack Installation Complete!" -ForegroundColor Green
Write-Host ""

# Prometheus
$prometheusSvc = kubectl get svc -n $Namespace -l "app.kubernetes.io/name=prometheus,app.kubernetes.io/component=prometheus" -o name | Select-Object -First 1
if ($prometheusSvc) {
    Write-Host "Prometheus:" -ForegroundColor Blue
    Write-Host "  Service: $prometheusSvc"
    Write-Host "  Port-forward: kubectl port-forward -n $Namespace $prometheusSvc 9090:9090"
    Write-Host "  URL: http://localhost:9090"
    Write-Host ""
}

# Grafana
$grafanaSvc = kubectl get svc -n $Namespace -l "app.kubernetes.io/name=grafana" -o name | Select-Object -First 1
if ($grafanaSvc) {
    Write-Host "Grafana:" -ForegroundColor Blue
    Write-Host "  Service: $grafanaSvc"
    Write-Host "  Port-forward: kubectl port-forward -n $Namespace $grafanaSvc 3000:80"
    Write-Host "  URL: http://localhost:3000"
    Write-Host "  Username: admin"
    Write-Host "  Password: admin123!"
    Write-Host ""
}

# Alertmanager
$alertmanagerSvc = kubectl get svc -n $Namespace -l "app.kubernetes.io/name=alertmanager" -o name | Select-Object -First 1
if ($alertmanagerSvc) {
    Write-Host "Alertmanager:" -ForegroundColor Blue
    Write-Host "  Service: $alertmanagerSvc"
    Write-Host "  Port-forward: kubectl port-forward -n $Namespace $alertmanagerSvc 9093:9093"
    Write-Host "  URL: http://localhost:9093"
    Write-Host ""
}

# Create ServiceMonitor for our application
Write-Host "Creating ServiceMonitor for PeerIslands application..." -ForegroundColor Blue

$serviceMonitorYaml = @"
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: peerislands-servicemonitor
  namespace: peerislands
  labels:
    app.kubernetes.io/name: peerislands
    app.kubernetes.io/instance: production
    app.kubernetes.io/component: monitoring
spec:
  selector:
    matchLabels:
      app.kubernetes.io/name: peerislands
      app.kubernetes.io/instance: production
      app.kubernetes.io/component: service
  endpoints:
  - port: http
    path: /metrics
    interval: 30s
    scrapeTimeout: 10s
"@

$serviceMonitorYaml | kubectl apply -f -

# Create PrometheusRule for application alerts
Write-Host "Creating PrometheusRule for application alerts..." -ForegroundColor Blue

$prometheusRuleYaml = @"
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: peerislands-alerts
  namespace: peerislands
  labels:
    app.kubernetes.io/name: peerislands
    app.kubernetes.io/instance: production
    app.kubernetes.io/component: monitoring
    prometheus: kube-prometheus
    role: alert-rules
spec:
  groups:
  - name: peerislands.rules
    rules:
    - alert: PeerIslandsAppDown
      expr: up{job="peerislands-service"} == 0
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "PeerIslands application is down"
        description: "PeerIslands application has been down for more than 5 minutes."
    
    - alert: PeerIslandsHighResponseTime
      expr: histogram_quantile(0.95, rate(http_request_duration_seconds_bucket{job="peerislands-service"}[5m])) > 1
      for: 10m
      labels:
        severity: warning
      annotations:
        summary: "High response time on PeerIslands application"
        description: "95th percentile response time is {{ `$value }}s for more than 10 minutes."
    
    - alert: PeerIslandsHighErrorRate
      expr: rate(http_requests_total{job="peerislands-service",status_code=~"5.."}[5m]) / rate(http_requests_total{job="peerislands-service"}[5m]) > 0.1
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "High error rate on PeerIslands application"
        description: "Error rate is {{ `$value | humanizePercentage }} for more than 5 minutes."
"@

$prometheusRuleYaml | kubectl apply -f -

Write-Host "✅ Monitoring stack installation completed successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "1. Access Grafana dashboard to view metrics"
Write-Host "2. Configure alert notification channels"
Write-Host "3. Import additional dashboards as needed"
Write-Host "4. Set up log aggregation (ELK stack or Azure Monitor)"
Write-Host ""
Write-Host "To get external IPs for services (if using LoadBalancer):" -ForegroundColor Blue
Write-Host "kubectl get svc -n $Namespace"
Write-Host ""
Write-Host "To check all monitoring pods:" -ForegroundColor Blue
Write-Host "kubectl get pods -n $Namespace"