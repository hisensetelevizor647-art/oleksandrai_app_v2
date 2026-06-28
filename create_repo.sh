#!/bin/bash

TOKEN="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"
REPO_NAME="oleksandrai_app_v2"
REPO_DESC="OleksandrAi Android application v2 with AI assistant, voice mode, and multi-language support"

echo "🚀 Creating GitHub repository..."

# Get username
USERNAME=$(curl -s -H "Authorization: token $TOKEN" https://api.github.com/user | grep -o '"login":"[^"]*"' | cut -d'"' -f4)
echo "👤 Username: $USERNAME"

# Create repository
curl -X POST \
  -H "Authorization: token $TOKEN" \
  -H "Accept: application/vnd.github.v3+json" \
  https://api.github.com/user/repos \
  -d "{\"name\":\"$REPO_NAME\",\"description\":\"$REPO_DESC\",\"private\":false,\"auto_init\":false}"

echo ""
echo "📤 Pushing code to GitHub..."

# Set remote
git remote set-url origin "https://${USERNAME}:${TOKEN}@github.com/${USERNAME}/${REPO_NAME}.git"

# Add and commit
git add .
git commit -m "Initial commit: OleksandrAi Android v2

- AI assistant with voice mode
- Multi-language support (UA, EN, SK)
- Chat with temporary mode
- File attachments and camera integration
- System updates with automatic checking
- Modern UI with dark theme"

# Push
git branch -M main
git push -u origin main

echo "✅ Code pushed successfully!"
echo "🎯 GitHub Actions will start building APK automatically"
echo "🔗 Repository: https://github.com/${USERNAME}/${REPO_NAME}"
echo "🔗 Actions: https://github.com/${USERNAME}/${REPO_NAME}/actions"