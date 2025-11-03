#!/bin/bash
#
# Daily Performance Report Generator
# This script generates a comprehensive daily report from Grafana dashboards
# and system metrics for the MicroApp production environment
#

set -euo pipefail

# Configuration
GRAFANA_URL="${GRAFANA_URL:-http://grafana.monitoring.svc.cluster.local}"
GRAFANA_API_KEY="${GRAFANA_API_KEY}"
NAMESPACE="${NAMESPACE:-microapp}"
REPORT_DATE=$(date +%Y-%m-%d)
REPORT_TIME=$(date +%H:%M:%S)
REPORT_DIR="/tmp/reports"
REPORT_FILE="${REPORT_DIR}/microapp-daily-report-${REPORT_DATE}.html"

# Email configuration
EMAIL_TO="${EMAIL_TO:-devops@microapp.internal}"
EMAIL_FROM="${EMAIL_FROM:-monitoring@microapp.internal}"
SMTP_SERVER="${SMTP_SERVER:-smtp.microapp.internal}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log() {
    echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Check prerequisites
check_prerequisites() {
    log "Checking prerequisites..."
    
    if ! command -v kubectl &> /dev/null; then
        error "kubectl is not installed or not in PATH"
        exit 1
    fi
    
    if ! command -v curl &> /dev/null; then
        error "curl is not installed"
        exit 1
    fi
    
    if [[ -z "${GRAFANA_API_KEY:-}" ]]; then
        error "GRAFANA_API_KEY environment variable is not set"
        exit 1
    fi
    
    # Test kubectl access
    if ! kubectl get nodes &> /dev/null; then
        error "Cannot access Kubernetes cluster"
        exit 1
    fi
    
    success "Prerequisites check passed"
}

# Create report directory
setup_report_dir() {
    log "Setting up report directory..."
    mkdir -p "${REPORT_DIR}"
    success "Report directory ready: ${REPORT_DIR}"
}

# Get cluster metrics
get_cluster_metrics() {
    log "Collecting cluster metrics..."
    
    # Node information
    NODE_COUNT=$(kubectl get nodes --no-headers | wc -l)
    READY_NODES=$(kubectl get nodes --no-headers | grep " Ready " | wc -l)
    
    # Pod information
    TOTAL_PODS=$(kubectl get pods --all-namespaces --no-headers | wc -l)
    RUNNING_PODS=$(kubectl get pods --all-namespaces --no-headers | grep "Running" | wc -l)
    FAILED_PODS=$(kubectl get pods --all-namespaces --no-headers | grep -E "(Failed|Error|CrashLoopBackOff)" | wc -l || echo "0")
    
    # Application specific metrics
    APP_PODS=$(kubectl get pods -n "${NAMESPACE}" --no-headers | wc -l)
    APP_RUNNING_PODS=$(kubectl get pods -n "${NAMESPACE}" --no-headers | grep "Running" | wc -l || echo "0")
    
    # HPA information
    HPA_INFO=$(kubectl get hpa -n "${NAMESPACE}" --no-headers 2>/dev/null || echo "No HPA configured")
    
    # Service information
    SERVICE_INFO=$(kubectl get services -n "${NAMESPACE}" --no-headers 2>/dev/null || echo "No services found")
    
    success "Cluster metrics collected"
}

# Get application metrics from Grafana
get_grafana_metrics() {
    log "Fetching metrics from Grafana..."
    
    local end_time=$(date +%s)000  # Current time in milliseconds
    local start_time=$(( end_time - 86400000 ))  # 24 hours ago
    
    # Query Prometheus via Grafana API for key metrics
    local queries=(
        "rate(http_requests_total{job=\"microapp-service\"}[1h])"
        "histogram_quantile(0.95, rate(http_request_duration_seconds_bucket{job=\"microapp-service\"}[1h]))"
        "rate(http_requests_total{job=\"microapp-service\",status_code=~\"5..\"}[1h])"
        "container_memory_usage_bytes{pod=~\"microapp-microservice-.*\"}"
        "rate(container_cpu_usage_seconds_total{pod=~\"microapp-microservice-.*\"}[1h])"
    )
    
    GRAFANA_METRICS=""
    for query in "${queries[@]}"; do
        local result=$(curl -s -H "Authorization: Bearer ${GRAFANA_API_KEY}" \
            "${GRAFANA_URL}/api/datasources/proxy/1/api/v1/query_range" \
            -G \
            --data-urlencode "query=${query}" \
            --data-urlencode "start=${start_time}" \
            --data-urlencode "end=${end_time}" \
            --data-urlencode "step=3600" 2>/dev/null || echo "Failed to fetch: ${query}")
        
        GRAFANA_METRICS="${GRAFANA_METRICS}\nQuery: ${query}\nResult: ${result}\n---\n"
    done
    
    success "Grafana metrics collected"
}

# Get recent events and logs
get_events_and_logs() {
    log "Collecting recent events and logs..."
    
    # Get recent events from the application namespace
    RECENT_EVENTS=$(kubectl get events -n "${NAMESPACE}" \
        --sort-by='.lastTimestamp' \
        --field-selector type!=Normal \
        -o custom-columns=TIME:.lastTimestamp,TYPE:.type,REASON:.reason,OBJECT:.involvedObject.name,MESSAGE:.message \
        2>/dev/null || echo "No recent events")
    
    # Get pod statuses
    POD_STATUSES=$(kubectl get pods -n "${NAMESPACE}" \
        -o custom-columns=NAME:.metadata.name,STATUS:.status.phase,RESTARTS:.status.containerStatuses[0].restartCount,AGE:.metadata.creationTimestamp \
        --no-headers 2>/dev/null || echo "No pods found")
    
    success "Events and logs collected"
}

# Generate HTML report
generate_html_report() {
    log "Generating HTML report..."
    
    cat > "${REPORT_FILE}" << EOF
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>MicroApp Daily Report - ${REPORT_DATE}</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; line-height: 1.6; }
        .header { background: #2c3e50; color: white; padding: 20px; border-radius: 5px; }
        .section { margin: 20px 0; padding: 15px; border: 1px solid #ddd; border-radius: 5px; }
        .metric { background: #f8f9fa; padding: 10px; margin: 5px 0; border-left: 4px solid #007bff; }
        .warning { border-left-color: #ffc107; background: #fff3cd; }
        .error { border-left-color: #dc3545; background: #f8d7da; }
        .success { border-left-color: #28a745; background: #d4edda; }
        table { width: 100%; border-collapse: collapse; margin: 10px 0; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background: #f2f2f2; }
        .code { background: #f4f4f4; padding: 10px; border-radius: 3px; font-family: monospace; white-space: pre-wrap; }
    </style>
</head>
<body>
    <div class="header">
        <h1>🚀 MicroApp Production Daily Report</h1>
        <p>Generated on: ${REPORT_DATE} at ${REPORT_TIME}</p>
    </div>

    <div class="section">
        <h2>📊 Executive Summary</h2>
        <div class="metric ${APP_RUNNING_PODS:-0} -eq ${APP_PODS:-0} && echo 'success' || echo 'warning'">
            <strong>Application Status:</strong> ${APP_RUNNING_PODS:-0}/${APP_PODS:-0} pods running
        </div>
        <div class="metric">
            <strong>Cluster Health:</strong> ${READY_NODES}/${NODE_COUNT} nodes ready
        </div>
        <div class="metric">
            <strong>Total Pods:</strong> ${RUNNING_PODS}/${TOTAL_PODS} running across cluster
        </div>
        <div class="metric ${FAILED_PODS:-0} -gt 0 && echo 'error' || echo 'success'">
            <strong>Failed Pods:</strong> ${FAILED_PODS:-0}
        </div>
    </div>

    <div class="section">
        <h2>🎯 Application Metrics</h2>
        <h3>Horizontal Pod Autoscaler Status</h3>
        <div class="code">${HPA_INFO}</div>
        
        <h3>Pod Status Details</h3>
        <div class="code">${POD_STATUSES}</div>
        
        <h3>Service Status</h3>
        <div class="code">${SERVICE_INFO}</div>
    </div>

    <div class="section">
        <h2>📈 Performance Metrics (24h)</h2>
        <p><em>Note: Detailed metrics require Grafana API access. Raw data below:</em></p>
        <div class="code">${GRAFANA_METRICS}</div>
    </div>

    <div class="section">
        <h2>⚠️ Recent Events & Alerts</h2>
        <div class="code">${RECENT_EVENTS}</div>
    </div>

    <div class="section">
        <h2>🔧 Recommendations</h2>
        <ul>
            <li>Monitor application pod restart counts for stability issues</li>
            <li>Check HPA scaling behavior during peak hours</li>
            <li>Review error rates and response times</li>
            <li>Ensure all monitoring alerts are properly configured</li>
            <li>Verify backup and disaster recovery procedures</li>
        </ul>
    </div>

    <div class="section">
        <h2>📞 Contact Information</h2>
        <p><strong>DevOps Team:</strong> devops@microapp.internal</p>
        <p><strong>On-call:</strong> +1-xxx-xxx-xxxx</p>
        <p><strong>Monitoring Dashboard:</strong> <a href="${GRAFANA_URL}">Grafana</a></p>
    </div>

    <footer style="margin-top: 40px; padding: 20px; background: #f8f9fa; border-radius: 5px; text-align: center;">
        <p>This report was automatically generated by the MicroApp monitoring system.</p>
        <p>Report generated at: ${REPORT_DATE} ${REPORT_TIME}</p>
    </footer>
</body>
</html>
EOF

    success "HTML report generated: ${REPORT_FILE}"
}

# Send email report
send_email_report() {
    log "Sending email report..."
    
    if command -v mail &> /dev/null; then
        mail -s "MicroApp Daily Report - ${REPORT_DATE}" \
             -r "${EMAIL_FROM}" \
             -a "Content-Type: text/html" \
             "${EMAIL_TO}" < "${REPORT_FILE}"
        success "Email report sent to ${EMAIL_TO}"
    else
        warning "Mail command not available. Report saved locally: ${REPORT_FILE}"
    fi
}

# Cleanup old reports
cleanup_old_reports() {
    log "Cleaning up reports older than 30 days..."
    find "${REPORT_DIR}" -name "microapp-daily-report-*.html" -mtime +30 -delete 2>/dev/null || true
    success "Cleanup completed"
}

# Main execution
main() {
    log "Starting MicroApp daily report generation..."
    
    check_prerequisites
    setup_report_dir
    get_cluster_metrics
    get_grafana_metrics
    get_events_and_logs
    generate_html_report
    send_email_report
    cleanup_old_reports
    
    success "Daily report generation completed successfully!"
    log "Report available at: ${REPORT_FILE}"
}

# Run if script is executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi