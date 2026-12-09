# Deploy Flutter Web to GitHub repository (connected to Vercel)
$ErrorActionPreference = "Stop"

Write-Host "1. Staging and committing build files in build/web..." -ForegroundColor Cyan
Set-Location -Path "$PSScriptRoot\build\web"

git add -A
$status = git status --porcelain
if ($status) {
    git commit -m "Update web build for Vercel deployment"
    Write-Host "Committed changes." -ForegroundColor Green
} else {
    Write-Host "No changes to commit or commit already staged." -ForegroundColor Yellow
}

Write-Host "2. Pushing to GitHub (origin main)..." -ForegroundColor Cyan
git push origin main

Write-Host "Done! Pushed to https://github.com/aaspkhan/srm-od-cse.git. Vercel will now automatically redeploy." -ForegroundColor Green
