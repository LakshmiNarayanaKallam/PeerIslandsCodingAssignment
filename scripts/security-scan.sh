#!/bin/bash
# Security scanning script for Terraform code

set -e

echo "🔍 Starting Terraform Security Scanning..."

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Create results directory
mkdir -p ./security-scan-results

# Function to check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Function to install Checkov
install_checkov() {
    echo -e "${BLUE}Installing Checkov...${NC}"
    pip install checkov
}

# Function to install Terrascan
install_terrascan() {
    echo -e "${BLUE}Installing Terrascan...${NC}"
    curl -L "$(curl -s https://api.github.com/repos/tenable/terrascan/releases/latest | grep -o -E "https://.+?_Linux_x86_64.tar.gz")" > terrascan.tar.gz
    tar -xf terrascan.tar.gz terrascan && rm terrascan.tar.gz
    sudo mv terrascan /usr/local/bin && terrascan version
}

# Function to install TFLint
install_tflint() {
    echo -e "${BLUE}Installing TFLint...${NC}"
    curl -s https://raw.githubusercontent.com/terraform-linters/tflint/master/install_linux.sh | bash
}

# Check and install tools
echo -e "${BLUE}Checking security scanning tools...${NC}"

if ! command_exists checkov; then
    install_checkov
fi

if ! command_exists terrascan; then
    install_terrascan
fi

if ! command_exists tflint; then
    install_tflint
fi

# Initialize TFLint
echo -e "${BLUE}Initializing TFLint...${NC}"
cd terraform
tflint --init
cd ..

# Run Checkov scan
echo -e "${BLUE}Running Checkov security scan...${NC}"
checkov -d ./terraform \
    --config-file .checkov.yml \
    --output cli \
    --output json \
    --output junitxml \
    --output sarif \
    --output-file-path ./security-scan-results/ \
    --download-external-modules \
    --compact \
    || echo -e "${YELLOW}Checkov found security issues (see results above)${NC}"

# Run Terrascan scan
echo -e "${BLUE}Running Terrascan security scan...${NC}"
terrascan scan \
    -t terraform \
    -d ./terraform \
    --config-path .terrascan_config.toml \
    -o json \
    --output-file ./security-scan-results/terrascan-results.json \
    || echo -e "${YELLOW}Terrascan found security issues (see results above)${NC}"

# Run TFLint
echo -e "${BLUE}Running TFLint...${NC}"
cd terraform
tflint --format json > ../security-scan-results/tflint-results.json || echo -e "${YELLOW}TFLint found issues${NC}"
cd ..

# Generate summary report
echo -e "${BLUE}Generating security scan summary...${NC}"
cat > ./security-scan-results/scan-summary.md << EOF
# Security Scan Summary

Generated on: $(date)

## Tools Used
- **Checkov**: Infrastructure as Code security scanner
- **Terrascan**: Cloud native infrastructure security scanner  
- **TFLint**: Terraform linter for best practices

## Scan Results

### Checkov Results
- Configuration file: \`.checkov.yml\`
- Results: \`checkov-results.json\`, \`checkov-results.sarif\`

### Terrascan Results  
- Configuration file: \`.terrascan_config.toml\`
- Results: \`terrascan-results.json\`

### TFLint Results
- Results: \`tflint-results.json\`

## Remediation
Review the detailed results in the JSON files and address any HIGH or CRITICAL severity findings.

## Continuous Monitoring
These scans are integrated into the CI/CD pipeline and will run automatically on every pull request.
EOF

echo -e "${GREEN}✅ Security scanning completed!${NC}"
echo -e "${BLUE}Results saved in ./security-scan-results/${NC}"
echo -e "${BLUE}Summary available in ./security-scan-results/scan-summary.md${NC}"

# Check if there are any critical issues
if [ -f "./security-scan-results/checkov-results.json" ]; then
    CRITICAL_COUNT=$(jq '.summary.failed_checks | length' ./security-scan-results/checkov-results.json 2>/dev/null || echo "0")
    if [ "$CRITICAL_COUNT" -gt 0 ]; then
        echo -e "${RED}⚠️  Found $CRITICAL_COUNT security issues that need attention${NC}"
        exit 1
    else
        echo -e "${GREEN}✅ No critical security issues found${NC}"
    fi
fi