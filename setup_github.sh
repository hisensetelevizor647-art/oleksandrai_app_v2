#!/bin/bash

# GitHub Repository Setup Script for OleksandrAi App
TOKEN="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"
REPO_NAME="oleksandrai_app_v2"
REPO_DESC="OleksandrAi Android application v2 with AI assistant, voice mode, and multi-language support"

echo "🚀 Setting up GitHub repository..."

# Check if gh CLI is installed
if ! command -v gh &> /dev/null; then
    echo "❌ GitHub CLI not found. Installing..."
    curl -fsSL https://cli.github.com/packages/github-cli.sh | sh
fi

# Authenticate with token
echo "🔐 Authenticating with GitHub..."
echo "$TOKEN" | gh auth login --with-token

# Create repository
echo "📦 Creating repository: $REPO_NAME"
gh repo create "$REPO_NAME" --public --description "$REPO_DESC" --source=. --remote=origin

# Push code
echo "📤 Pushing code to GitHub..."
git remote set-url origin "https://github.com/$USER/$REPO_NAME.git"
git branch -M main
git add .
git commit -m "Initial commit: OleksandrAi Android v2

- AI assistant with voice mode
- Multi-language support (UA, EN, SK)
- Chat with temporary mode
- File attachments and camera integration
- System updates with automatic checking
- Modern UI with dark theme"

git push -u origin main

echo "✅ Repository setup completed!"
echo "🔗 Repository URL: https://github.com/$USER/$REPO_NAME"
echo "🎯 GitHub Actions will automatically build APK on push"