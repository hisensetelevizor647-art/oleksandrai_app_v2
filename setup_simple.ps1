# Simple GitHub setup using curl
$TOKEN = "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"
$REPO_NAME = "oleksandrai_app_v2"

Write-Host "Getting GitHub username..." -ForegroundColor Cyan
$userJson = curl.exe -s -H "Authorization: token $TOKEN" https://api.github.com/user
$userObj = $userJson | ConvertFrom-Json
$USERNAME = $userObj.login

Write-Host "Username: $USERNAME" -ForegroundColor Yellow

Write-Host "Creating repository..." -ForegroundColor Cyan
$repoJson = curl.exe -X POST -H "Authorization: token $TOKEN" -H "Accept: application/vnd.github.v3+json" https://api.github.com/user/repos -d "{\"name\":\"$REPO_NAME\",\"description\":\"OleksandrAi Android v2\",\"private\":false,\"auto_init\":false}"

Write-Host "Setting git remote..." -ForegroundColor Cyan
git remote set-url origin "https://${USERNAME}:${TOKEN}@github.com/${USERNAME}/${REPO_NAME}.git"

Write-Host "Adding files..." -ForegroundColor Cyan
git add .

Write-Host "Committing..." -ForegroundColor Cyan
git commit -m "Initial commit: OleksandrAi Android v2"

Write-Host "Pushing..." -ForegroundColor Cyan
git branch -M main
git push -u origin main

Write-Host "Done!" -ForegroundColor Green