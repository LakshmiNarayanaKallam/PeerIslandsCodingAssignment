#!/bin/bash
# Script to install and configure monitoring stack (Prometheus + Grafana) on AKS

set -e

echo "🔧 Installing Monitoring Stack on AKS..."

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
NAMESPACE="monitoring"
RELEASE_NAME="kube-prometheus-stack"
HELM_REPO_NAME="prometheus-community"
HELM_REPO_URL="https://prometheus-community.github.io/helm-charts"
CHART_NAME="kube-prometheus-stack"

# Function to check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Check prerequisites
echo -e "${BLUE}Checking prerequisites...${NC}"

if ! command_exists kubectl; then
    echo -e "${RED}Error: kubectl is not installed${NC}"
    exit 1
fi

if ! command_exists helm; then
    echo -e "${RED}Error: helm is not installed${NC}"
    exit 1
fi

# Check if connected to AKS cluster
if ! kubectl cluster-info >/dev/null 2>&1; then
    echo -e "${RED}Error: Not connected to Kubernetes cluster${NC}"
    echo "Please run: az aks get-credentials --resource-group <RG_NAME> --name <AKS_NAME>"
    exit 1
fi

echo -e "${GREEN}✅ Prerequisites check passed${NC}"

# Create monitoring namespace
echo -e "${BLUE}Creating monitoring namespace...${NC}"
kubectl create namespace $NAMESPACE --dry-run=client -o yaml | kubectl apply -f -

# Add Helm repository
echo -e "${BLUE}Adding Helm repository...${NC}"
helm repo add $HELM_REPO_NAME $HELM_REPO_URL
helm repo update

# Install kube-prometheus-stack
echo -e "${BLUE}Installing kube-prometheus-stack...${NC}"
helm upgrade --install $RELEASE_NAME $HELM_REPO_NAME/$CHART_NAME \
    --namespace $NAMESPACE \
    --values ./prometheus-values.yaml \
    --wait \
    --timeout 600s

# Wait for pods to be ready
echo -e "${BLUE}Waiting for monitoring pods to be ready...${NC}"
kubectl wait --for=condition=ready pod -l "app.kubernetes.io/name=prometheus" -n $NAMESPACE --timeout=300s
kubectl wait --for=condition=ready pod -l "app.kubernetes.io/name=grafana" -n $NAMESPACE --timeout=300s
kubectl wait --for=condition=ready pod -l "app.kubernetes.io/name=alertmanager" -n $NAMESPACE --timeout=300s

# Get service information
echo -e "${BLUE}Getting service information...${NC}"
echo ""
echo -e "${GREEN}📊 Monitoring Stack Installation Complete!${NC}"
echo ""

# Prometheus
PROMETHEUS_SVC=$(kubectl get svc -n $NAMESPACE -l "app.kubernetes.io/name=prometheus,app.kubernetes.io/component=prometheus" -o name | head -1)
if [ ! -z "$PROMETHEUS_SVC" ]; then
    echo -e "${BLUE}Prometheus:${NC}"
    echo "  Service: $PROMETHEUS_SVC"
    echo "  Port-forward: kubectl port-forward -n $NAMESPACE $PROMETHEUS_SVC 9090:9090"
    echo "  URL: http://localhost:9090"
    echo ""
fi

# Grafana
GRAFANA_SVC=$(kubectl get svc -n $NAMESPACE -l "app.kubernetes.io/name=grafana" -o name | head -1)
if [ ! -z "$GRAFANA_SVC" ]; then
    echo -e "${BLUE}Grafana:${NC}"
    echo "  Service: $GRAFANA_SVC"
    echo "  Port-forward: kubectl port-forward -n $NAMESPACE $GRAFANA_SVC 3000:80"
    echo "  URL: http://localhost:3000"
    echo "  Username: admin"
    echo "  Password: admin123!"
    echo ""
fi

# Alertmanager
ALERTMANAGER_SVC=$(kubectl get svc -n $NAMESPACE -l "app.kubernetes.io/name=alertmanager" -o name | head -1)
if [ ! -z "$ALERTMANAGER_SVC" ]; then
    echo -e "${BLUE}Alertmanager:${NC}"
    echo "  Service: $ALERTMANAGER_SVC"
    echo "  Port-forward: kubectl port-forward -n $NAMESPACE $ALERTMANAGER_SVC 9093:9093"
    echo "  URL: http://localhost:9093"
    echo ""
fi

# Create ServiceMonitor for our application
echo -e "${BLUE}Creating ServiceMonitor for PeerIslands application...${NC}"
cat <<EOF | kubectl apply -f -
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
EOF

# Create PrometheusRule for application alerts
echo -e "${BLUE}Creating PrometheusRule for application alerts...${NC}"
cat <<EOF | kubectl apply -f -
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
        description: "95th percentile response time is {{ \$value }}s for more than 10 minutes."
    
    - alert: PeerIslandsHighErrorRate
      expr: rate(http_requests_total{job="peerislands-service",status_code=~"5.."}[5m]) / rate(http_requests_total{job="peerislands-service"}[5m]) > 0.1
      for: 5m
      labels:
        severity: critical
      annotations:
        summary: "High error rate on PeerIslands application"
        description: "Error rate is {{ \$value | humanizePercentage }} for more than 5 minutes."
    
    - alert: PeerIslandsHighMemoryUsage
      expr: container_memory_usage_bytes{pod=~"peerislands-microservice-.*"} / container_spec_memory_limit_bytes > 0.9
      for: 10m
      labels:
        severity: warning
      annotations:
        summary: "High memory usage on PeerIslands pods"
        description: "Memory usage is above 90% for more than 10 minutes."
    
    - alert: PeerIslandsHighCPUUsage
      expr: rate(container_cpu_usage_seconds_total{pod=~"peerislands-microservice-.*"}[5m]) / (container_spec_cpu_quota / container_spec_cpu_period) > 0.8
      for: 15m
      labels:
        severity: warning
      annotations:
        summary: "High CPU usage on PeerIslands pods"
        description: "CPU usage is above 80% for more than 15 minutes."
EOF

# Install custom dashboards
echo -e "${BLUE}Installing custom Grafana dashboards...${NC}"

# Create PeerIslands Application Dashboard
kubectl create configmap peerislands-dashboard \
    --from-file=./grafana-dashboards/ \
    --namespace=$NAMESPACE \
    --dry-run=client -o yaml | kubectl apply -f -

# Label the configmap so Grafana picks it up
kubectl label configmap peerislands-dashboard \
    grafana_dashboard=1 \
    --namespace=$NAMESPACE

echo -e "${GREEN}✅ Monitoring stack installation completed successfully!${NC}"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "1. Access Grafana dashboard to view metrics"
echo "2. Configure alert notification channels"
echo "3. Import additional dashboards as needed"
echo "4. Set up log aggregation (ELK stack or Azure Monitor)"
echo ""
echo -e "${BLUE}To get external IPs for services (if using LoadBalancer):${NC}"
echo "kubectl get svc -n $NAMESPACE"
echo ""
echo -e "${BLUE}To check all monitoring pods:${NC}"
echo "kubectl get pods -n $NAMESPACE"