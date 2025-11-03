# CI/CD Pipeline Documentation

This document provides comprehensive information about the GitHub Actions CI/CD pipeline implementation for the PeerIslands microservice project.

## Pipeline Overview

The CI/CD pipeline consists of two main workflows:

1. **Application CI/CD Pipeline** (`.github/workflows/ci-cd.yml`)
2. **Infrastructure Deployment Pipeline** (`.github/workflows/terraform.yml`)

## Application CI/CD Pipeline

### Workflow Triggers

- **Push to main/develop**: Full CI/CD pipeline execution
- **Pull Request to main**: Security scanning and testing only
- **Manual Dispatch**: Configurable environment deployment

### Pipeline Stages

#### 1. Security & Code Quality (`security-scan`)

**Purpose**: Validate code security and quality before deployment

**Steps**:
- Code checkout and Node.js setup
- Dependency installation and ESLint analysis
- Security audit with `npm audit`
- Infrastructure security scanning with Checkov
- Kubernetes manifest scanning
- Filesystem vulnerability scanning with Trivy
- SARIF results upload to GitHub Security tab

**Artifacts**:
- ESLint results
- Checkov SARIF reports
- Trivy vulnerability reports

#### 2. Testing (`test`)

**Purpose**: Execute unit and integration tests

**Steps**:
- Node.js environment setup
- Dependency installation
- Test execution with coverage reporting
- Coverage upload to Codecov

**Artifacts**:
- Test results
- Coverage reports

#### 3. Build & Push (`build`)

**Purpose**: Build and publish container images

**Prerequisites**: Successful security scan and tests

**Steps**:
- Docker Buildx setup
- Azure Container Registry authentication
- Image metadata extraction
- Multi-stage Docker build with caching
- Container vulnerability scanning
- Image push to ACR

**Outputs**:
- Container image tags
- Image digest
- Vulnerability scan results

#### 4. Deploy (`deploy`)

**Purpose**: Deploy application to AKS cluster

**Prerequisites**: Successful build stage

**Steps**:
- Azure authentication and kubectl setup
- AKS credentials retrieval
- Helm installation
- Kubernetes manifest deployment
- Rolling update execution
- Smoke tests
- Deployment verification

**Environment**: Configurable (dev/staging/prod)

#### 5. Notification (`notify`)

**Purpose**: Notify stakeholders of deployment status

**Steps**:
- Success/failure notifications
- Webhook integrations (configurable)

### Environment Configuration

The pipeline supports multiple deployment environments:

#### Development Environment
- **Trigger**: Automatic on push to `develop` branch
- **Approval**: Not required
- **Resources**: Scaled-down configuration

#### Staging Environment
- **Trigger**: Manual dispatch or push to `staging` branch
- **Approval**: Required from designated reviewers
- **Resources**: Production-like configuration

#### Production Environment
- **Trigger**: Manual dispatch only
- **Approval**: Required from multiple reviewers
- **Resources**: Full production configuration

## Infrastructure Deployment Pipeline

### Workflow Triggers

- **Push to main**: Infrastructure changes in `terraform/` directory
- **Pull Request**: Terraform planning and validation
- **Manual Dispatch**: Configurable Terraform actions (plan/apply/destroy)

### Pipeline Stages

#### 1. Terraform Security (`terraform-security`)

**Purpose**: Validate infrastructure security and compliance

**Steps**:
- Terraform format and validation checks
- Checkov security scanning
- Terrascan policy enforcement
- SARIF results upload

#### 2. Terraform Plan (`terraform-plan`)

**Purpose**: Generate and review infrastructure changes

**Conditions**: Pull requests or manual plan action

**Steps**:
- Terraform initialization with remote state
- Variable file generation
- Plan execution and artifact storage
- Pull request comment with plan details

#### 3. Terraform Apply (`terraform-apply`)

**Purpose**: Deploy infrastructure changes

**Conditions**: Push to main or manual apply action

**Steps**:
- Terraform initialization and variable setup
- Infrastructure deployment
- Output extraction and environment variable setup
- Deployment summary generation

#### 4. Terraform Destroy (`terraform-destroy`)

**Purpose**: Clean up infrastructure resources

**Conditions**: Manual trigger only

**Steps**:
- Confirmation through protected environment
- Terraform destruction execution

## Security Integration

### Static Analysis

#### Code Quality
- **ESLint**: JavaScript/TypeScript code analysis
- **npm audit**: Dependency vulnerability scanning
- **CodeQL**: Semantic code analysis (optional)

#### Infrastructure Security
- **Checkov**: Terraform and Kubernetes security scanning
- **Terrascan**: Infrastructure policy enforcement
- **TFLint**: Terraform best practices validation

### Container Security

#### Image Scanning
- **Trivy**: Multi-layer vulnerability scanning
- **Docker Scout**: Security best practices validation
- **Grype**: Vulnerability database scanning (optional)

#### Runtime Security
- **Falco**: Runtime security monitoring (deployable)
- **OPA Gatekeeper**: Policy enforcement in Kubernetes

### Secrets Management

#### GitHub Secrets
```yaml
# Required secrets for pipeline execution
AZURE_CREDENTIALS:     # Service principal JSON
ACR_USERNAME:         # Container registry username  
ACR_PASSWORD:         # Container registry password
```

#### GitHub Variables
```yaml
# Configuration variables
ACR_LOGIN_SERVER:           # Container registry URL
AZURE_RESOURCE_GROUP:       # Target resource group
AKS_CLUSTER_NAME:          # AKS cluster name
AZURE_LOCATION:            # Azure region
TF_STATE_RESOURCE_GROUP:   # Terraform state storage RG
TF_STATE_STORAGE_ACCOUNT:  # Terraform state storage account
TF_STATE_CONTAINER:        # Terraform state container
ADMIN_SOURCE_IP:           # Admin access IP restriction
```

## Pipeline Configuration

### Branch Protection Rules

Configure the following branch protection rules for `main`:

```yaml
# Required status checks
required_status_checks:
  - security-scan
  - test
  - terraform-security

# Additional protections
enforce_admins: true
required_approving_reviews: 2
dismiss_stale_reviews: true
require_code_owner_reviews: true
```

### Environment Protection

#### Development Environment
```yaml
environment:
  name: dev
  protection_rules:
    required_reviewers: []
    wait_timer: 0
```

#### Production Environment
```yaml
environment:
  name: prod
  protection_rules:
    required_reviewers: 
      - devops-team
      - security-team
    wait_timer: 5  # 5 minutes
```

## Monitoring and Observability

### Pipeline Metrics

The pipeline tracks the following metrics:

- **Build Success Rate**: Percentage of successful builds
- **Deployment Frequency**: Number of deployments per day/week
- **Lead Time**: Time from commit to production deployment
- **Mean Time to Recovery**: Time to resolve failed deployments

### Notifications

#### Success Notifications
- Slack/Teams integration for successful deployments
- Email notifications to stakeholders
- Status badges in README

#### Failure Notifications
- Immediate alerts for pipeline failures
- Detailed error logs and troubleshooting guides
- Escalation procedures for critical failures

## Troubleshooting

### Common Pipeline Issues

#### Authentication Failures
```bash
# Check service principal permissions
az role assignment list --assignee <service-principal-id>

# Verify ACR access
az acr login --name <registry-name>
```

#### Build Failures
```bash
# Check build logs
docker build --no-cache -t test-image .

# Verify dependencies
npm audit --audit-level high
```

#### Deployment Failures
```bash
# Check AKS connectivity
kubectl cluster-info

# Verify resource quotas
kubectl describe nodes
kubectl get events --sort-by=.metadata.creationTimestamp
```

### Debug Mode

Enable debug mode for detailed pipeline logging:

```yaml
# Add to workflow environment
env:
  ACTIONS_STEP_DEBUG: true
  ACTIONS_RUNNER_DEBUG: true
```

### Pipeline Recovery

#### Failed Deployment Recovery
1. Check deployment status: `kubectl rollout status deployment/app-name`
2. Review logs: `kubectl logs -l app=your-app --previous`
3. Rollback if necessary: `kubectl rollout undo deployment/app-name`

#### State Corruption Recovery
1. Backup current state
2. Force unlock if needed: `terraform force-unlock <lock-id>`
3. Import resources if necessary
4. Re-run pipeline

## Best Practices

### Security
- Use least privilege access for service principals
- Rotate secrets regularly
- Enable audit logging for all pipeline activities
- Implement security scanning gates

### Performance
- Use Docker layer caching for faster builds
- Parallelize independent jobs
- Cache dependencies between runs
- Optimize container image sizes

### Reliability
- Implement proper error handling and retries
- Use health checks and readiness probes
- Implement circuit breakers for external dependencies
- Maintain deployment rollback capabilities

### Monitoring
- Track pipeline metrics and trends
- Set up alerting for pipeline failures
- Regular review of security scan results
- Performance optimization based on metrics

## Advanced Features

### Multi-Environment Promotion

Implement promotion pipelines:

```yaml
# Promote from dev to staging
promotion-staging:
  if: github.event.workflow_run.conclusion == 'success'
  runs-on: ubuntu-latest
  needs: [deploy-dev]
  environment: staging
```

### Blue-Green Deployments

Configure blue-green deployment strategy:

```yaml
# Deploy to blue environment
deploy-blue:
  strategy:
    blue_green:
      enabled: true
      auto_promote: false
```

### Canary Releases

Implement canary deployment with Flagger:

```yaml
# Canary deployment configuration
canary:
  enabled: true
  traffic_percentage: 10
  success_threshold: 99.9
```

## Compliance and Governance

### Audit Trail
- All pipeline activities are logged
- Git commits linked to deployments
- Approval workflows tracked
- Security scan results archived

### Compliance Controls
- SOC 2 compliance considerations
- GDPR data handling requirements
- Industry-specific regulations
- Change management procedures

This pipeline implementation provides a robust, secure, and scalable foundation for continuous integration and deployment of the PeerIslands microservice application.