# GitHub Repository Setup Script for OleksandrAi App
$TOKEN = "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"
$REPO_NAME = "oleksandrai_app_v2"
$REPO_DESC = "OleksandrAi Android application v2 with AI assistant, voice mode, and multi-language support"

Write-Host "🚀 Setting up GitHub repository..." -ForegroundColor Cyan

# Check if gh CLI is installed
$ghCli = Get-Command gh -ErrorAction SilentlyContinue
if (-not $ghCli) {
    Write-Host "❌ GitHub CLI not found. Installing..." -ForegroundColor Yellow
    winget install GitHub.cli
}

# Authenticate with token
Write-Host "🔐 Authenticating with GitHub..." -ForegroundColor Yellow
$TOKEN | gh auth login --with-token

# Get username
$USER = gh api user --jq '.login'

# Create repository
Write-Host "📦 Creating repository: $REPO_NAME" -ForegroundColor Blue
gh repo create "$USER/$REPO_NAME" --public --description $REPO_DESC --source=. --remote=origin

# Initialize git if needed
if (-not (Test-Path .git)) {
    git init
}

# Set remote
git remote set-url origin "https://github.com/$USER/$REPO_NAME.git"

# Add files
git add .

# Commit
git commit -m "Initial commit: OleksandrAi Android v2

- AI assistant with voice mode
- Multi-language support (UA, EN, SK)
- Chat with temporary mode
- File attachments and camera integration
- System updates with automatic checking
- Modern UI with dark theme"

# Push
Write-Host "📤 Pushing code to GitHub..." -ForegroundColor Blue
git branch -M main
git push -u origin main

Write-Host "✅ Repository setup completed!" -ForegroundColor Green
Write-Host "🔗 Repository URL: https://github.com/$USER/$REPO_NAME" -ForegroundColor Yellow
Write-Host "🎯 GitHub Actions will automatically build APK on push" -ForegroundColor Yellow
