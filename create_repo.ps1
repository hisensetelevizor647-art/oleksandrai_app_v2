# Create GitHub repository using API
$TOKEN = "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"
$REPO_NAME = "oleksandrai_app_v2"
$REPO_DESC = "OleksandrAi Android application v2 with AI assistant, voice mode, and multi-language support"

Write-Host "🚀 Creating GitHub repository..." -ForegroundColor Cyan

$headers = @{
    Authorization = "Bearer $TOKEN"
    Accept = "application/vnd.github.v3+json"
}

$userResponse = Invoke-RestMethod -Uri "https://api.github.com/user" -Headers $headers
$USERNAME = $userResponse.login

Write-Host "👤 Username: $USERNAME" -ForegroundColor Yellow

$body = @{
    name = $REPO_NAME
    description = $REPO_DESC
    private = $false
    auto_init = $false
} | ConvertTo-Json

try {
    $response = Invoke-RestMethod -Uri "https://api.github.com/user/repos" -Method POST -Headers $headers -Body $body -ContentType "application/json"
    Write-Host "✅ Repository created successfully!" -ForegroundColor Green
    Write-Host "🔗 URL: $($response.html_url)" -ForegroundColor Yellow
}
catch {
    if ($_.Exception.Response.StatusCode -eq 422) {
        Write-Host "⚠️ Repository already exists, continuing..." -ForegroundColor Yellow
    }
    else {
        Write-Host "❌ Error creating repository: $_" -ForegroundColor Red
        exit 1
    }
}

$remoteUrl = "https://${USERNAME}:${TOKEN}@github.com/${USERNAME}/${REPO_NAME}.git"
git remote set-url origin $remoteUrl

Write-Host "📤 Pushing code to GitHub..." -ForegroundColor Cyan

git add .
git commit -m "Initial commit: OleksandrAi Android v2

- AI assistant with voice mode
- Multi-language support (UA, EN, SK)
- Chat with temporary mode
- File attachments and camera integration
- System updates with automatic checking
- Modern UI with dark theme"

git branch -M main
git push -u origin main

Write-Host "✅ Code pushed successfully!" -ForegroundColor Green
Write-Host "🎯 GitHub Actions will start building APK automatically" -ForegroundColor Yellow
Write-Host "🔗 Repository: https://github.com/${USERNAME}/${REPO_NAME}" -ForegroundColor Yellow
Write-Host "🔗 Actions: https://github.com/${USERNAME}/${REPO_NAME}/actions" -ForegroundColor Yellow