# PowerShell script for security scanning on Windows
# Security scanning script for Terraform code

param(
    [switch]$InstallTools = $false,
    [string]$OutputPath = "./security-scan-results"
)

# Set error action preference
$ErrorActionPreference = "Continue"

Write-Host "🔍 Starting Terraform Security Scanning..." -ForegroundColor Cyan

# Create results directory
if (!(Test-Path $OutputPath)) {
    New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
}

# Function to check if command exists
function Test-Command {
    param($CommandName)
    return Get-Command $CommandName -ErrorAction SilentlyContinue
}

# Function to install Checkov
function Install-Checkov {
    Write-Host "Installing Checkov..." -ForegroundColor Blue
    try {
        pip install checkov
        Write-Host "✅ Checkov installed successfully" -ForegroundColor Green
    }
    catch {
        Write-Host "❌ Failed to install Checkov: $_" -ForegroundColor Red
    }
}

# Function to install Terrascan
function Install-Terrascan {
    Write-Host "Installing Terrascan..." -ForegroundColor Blue
    try {
        # Download Terrascan for Windows
        $latestRelease = Invoke-RestMethod -Uri "https://api.github.com/repos/tenable/terrascan/releases/latest"
        $downloadUrl = $latestRelease.assets | Where-Object { $_.name -like "*Windows_x86_64.zip" } | Select-Object -ExpandProperty browser_download_url
        
        Invoke-WebRequest -Uri $downloadUrl -OutFile "terrascan.zip"
        Expand-Archive -Path "terrascan.zip" -DestinationPath "." -Force
        Remove-Item "terrascan.zip"
        
        # Move to a directory in PATH or current directory
        Move-Item "terrascan.exe" "$env:USERPROFILE\.local\bin\terrascan.exe" -Force
        
        # Add to PATH if not already there
        $userPath = [Environment]::GetEnvironmentVariable("PATH", "User")
        $localBinPath = "$env:USERPROFILE\.local\bin"
        if ($userPath -notlike "*$localBinPath*") {
            [Environment]::SetEnvironmentVariable("PATH", "$userPath;$localBinPath", "User")
        }
        
        Write-Host "✅ Terrascan installed successfully" -ForegroundColor Green
    }
    catch {
        Write-Host "❌ Failed to install Terrascan: $_" -ForegroundColor Red
    }
}

# Check and install tools if requested
if ($InstallTools) {
    Write-Host "Checking security scanning tools..." -ForegroundColor Blue
    
    if (!(Test-Command "checkov")) {
        Install-Checkov
    }
    
    if (!(Test-Command "terrascan")) {
        Install-Terrascan
    }
}

# Run Checkov scan
Write-Host "Running Checkov security scan..." -ForegroundColor Blue
try {
    $checkovArgs = @(
        "-d", "./terraform",
        "--config-file", ".checkov.yml",
        "--output", "cli",
        "--output", "json",
        "--output", "junitxml", 
        "--output", "sarif",
        "--output-file-path", $OutputPath,
        "--download-external-modules",
        "--compact"
    )
    
    & checkov @checkovArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "⚠️ Checkov found security issues (see results above)" -ForegroundColor Yellow
    }
}
catch {
    Write-Host "❌ Error running Checkov: $_" -ForegroundColor Red
}

# Run Terrascan scan
Write-Host "Running Terrascan security scan..." -ForegroundColor Blue
try {
    $terrascanArgs = @(
        "scan",
        "-t", "terraform",
        "-d", "./terraform",
        "--config-path", ".terrascan_config.toml",
        "-o", "json",
        "--output-file", "$OutputPath/terrascan-results.json"
    )
    
    & terrascan @terrascanArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "⚠️ Terrascan found security issues (see results above)" -ForegroundColor Yellow
    }
}
catch {
    Write-Host "❌ Error running Terrascan: $_" -ForegroundColor Red
}

# Generate summary report
Write-Host "Generating security scan summary..." -ForegroundColor Blue
$summaryContent = @"
# Security Scan Summary

Generated on: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')

## Tools Used
- **Checkov**: Infrastructure as Code security scanner
- **Terrascan**: Cloud native infrastructure security scanner

## Scan Results

### Checkov Results
- Configuration file: `.checkov.yml`
- Results: `checkov-results.json`, `checkov-results.sarif`

### Terrascan Results  
- Configuration file: `.terrascan_config.toml`
- Results: `terrascan-results.json`

## Remediation
Review the detailed results in the JSON files and address any HIGH or CRITICAL severity findings.

## Continuous Monitoring
These scans are integrated into the CI/CD pipeline and will run automatically on every pull request.
"@

$summaryContent | Out-File -FilePath "$OutputPath/scan-summary.md" -Encoding UTF8

Write-Host "✅ Security scanning completed!" -ForegroundColor Green
Write-Host "Results saved in $OutputPath" -ForegroundColor Blue
Write-Host "Summary available in $OutputPath/scan-summary.md" -ForegroundColor Blue

# Check if there are any critical issues
$checkovResultsPath = "$OutputPath/checkov-results.json"
if (Test-Path $checkovResultsPath) {
    try {
        $checkovResults = Get-Content $checkovResultsPath | ConvertFrom-Json
        $criticalCount = $checkovResults.summary.failed_checks.Count
        if ($criticalCount -gt 0) {
            Write-Host "⚠️ Found $criticalCount security issues that need attention" -ForegroundColor Red
            exit 1
        } else {
            Write-Host "✅ No critical security issues found" -ForegroundColor Green
        }
    }
    catch {
        Write-Host "Unable to parse Checkov results for summary" -ForegroundColor Yellow
    }
}