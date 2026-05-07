#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Jenkins Pipeline 觸發範例腳本

.DESCRIPTION
    這是一個範例腳本,展示如何使用 trigger-jenkins-pipeline.ps1
    請複製此檔案並修改參數以符合您的環境

.NOTES
    使用前請先設定環境變數:
    $env:JENKINS_URL = "http://your-jenkins.example.com:8080"
    $env:JENKINS_USER = "your-username"
    $env:JENKINS_TOKEN = "your-api-token"
#>

# ============================================
# 設定區 - 請修改以下參數
# ============================================

# Jenkins 設定 (建議使用環境變數)
$JenkinsUrl = $env:JENKINS_URL ?? "http://jenkins.example.com:8080"
$Username = $env:JENKINS_USER ?? "admin"
$ApiToken = $env:JENKINS_TOKEN ?? "請設定 JENKINS_TOKEN 環境變數"

# Pipeline 設定
$JobName = "qse-gcm-scan"

# 掃描目標
$TargetRepo = "https://git.example.com/project/insecure-bank.git"
$Branch = "main"
$NotifyTo = "security@example.com"

# 執行選項
$WaitForCompletion = $true  # 設為 $false 則觸發後立即返回
$PollInterval = 10          # 輪詢間隔 (秒)

# ============================================
# 執行區 - 通常不需要修改
# ============================================

# 檢查環境變數
if ($ApiToken -eq "請設定 JENKINS_TOKEN 環境變數") {
    Write-Host "❌ 錯誤: 請先設定 JENKINS_TOKEN 環境變數" -ForegroundColor Red
    Write-Host ""
    Write-Host "設定方式:" -ForegroundColor Yellow
    Write-Host '  $env:JENKINS_TOKEN = "your-api-token"' -ForegroundColor Gray
    Write-Host ""
    Write-Host "或在 PowerShell Profile 中設定:" -ForegroundColor Yellow
    Write-Host '  notepad $PROFILE' -ForegroundColor Gray
    Write-Host '  # 加入: $env:JENKINS_TOKEN = "your-api-token"' -ForegroundColor Gray
    exit 1
}

# 取得腳本目錄
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# 執行觸發腳本
$params = @{
    JenkinsUrl = $JenkinsUrl
    JobName = $JobName
    Username = $Username
    ApiToken = $ApiToken
    TargetRepo = $TargetRepo
    Branch = $Branch
    NotifyTo = $NotifyTo
    PollInterval = $PollInterval
}

if ($WaitForCompletion) {
    $params['WaitForCompletion'] = $true
}

& "$ScriptDir\trigger-jenkins-pipeline.ps1" @params
