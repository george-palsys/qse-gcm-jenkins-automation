#!/usr/bin/env pwsh
<#
.SYNOPSIS
    觸發 Jenkins Pipeline 構建 (使用 REST API)

.DESCRIPTION
    透過 Jenkins REST API 觸發 QSE → GCM 自動化掃描 Pipeline
    支援參數化構建和構建狀態查詢

.PARAMETER JenkinsUrl
    Jenkins 伺服器 URL (例如: http://jenkins.example.com:8080)

.PARAMETER JobName
    Jenkins Job 名稱 (例如: qse-gcm-scan)

.PARAMETER Username
    Jenkins 使用者名稱

.PARAMETER ApiToken
    Jenkins API Token (從 Jenkins 使用者設定頁面取得)

.PARAMETER TargetRepo
    要掃描的 Git repository URL

.PARAMETER Branch
    要掃描的分支 (預設: main)

.PARAMETER NotifyTo
    通知收件人 Email (預設: team@example.com)

.PARAMETER WaitForCompletion
    是否等待構建完成 (預設: false)

.PARAMETER PollInterval
    輪詢構建狀態的間隔秒數 (預設: 10)

.EXAMPLE
    .\trigger-jenkins-pipeline.ps1 -JenkinsUrl "http://jenkins.local:8080" `
        -JobName "qse-gcm-scan" `
        -Username "admin" `
        -ApiToken "11234567890abcdef" `
        -TargetRepo "https://github.com/example/repo.git" `
        -Branch "main" `
        -NotifyTo "security@example.com"

.EXAMPLE
    # 觸發並等待完成
    .\trigger-jenkins-pipeline.ps1 -JenkinsUrl "http://jenkins.local:8080" `
        -JobName "qse-gcm-scan" `
        -Username "admin" `
        -ApiToken "11234567890abcdef" `
        -TargetRepo "https://github.com/example/repo.git" `
        -WaitForCompletion

.NOTES
    Author: George
    Date: 2026-05-07
    Version: 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$JenkinsUrl,

    [Parameter(Mandatory=$true)]
    [string]$JobName,

    [Parameter(Mandatory=$true)]
    [string]$Username,

    [Parameter(Mandatory=$true)]
    [string]$ApiToken,

    [Parameter(Mandatory=$true)]
    [string]$TargetRepo,

    [Parameter(Mandatory=$false)]
    [string]$Branch = "main",

    [Parameter(Mandatory=$false)]
    [string]$NotifyTo = "team@example.com",

    [Parameter(Mandatory=$false)]
    [switch]$WaitForCompletion,

    [Parameter(Mandatory=$false)]
    [int]$PollInterval = 10
)

# 設定錯誤處理
$ErrorActionPreference = "Stop"

# 移除 URL 尾部的斜線
$JenkinsUrl = $JenkinsUrl.TrimEnd('/')

# 建立 Basic Auth header
$base64AuthInfo = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${Username}:${ApiToken}"))
$headers = @{
    "Authorization" = "Basic $base64AuthInfo"
    "Content-Type" = "application/x-www-form-urlencoded"
}

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Jenkins Pipeline 觸發工具" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Jenkins URL:    $JenkinsUrl" -ForegroundColor Yellow
Write-Host "Job Name:       $JobName" -ForegroundColor Yellow
Write-Host "Target Repo:    $TargetRepo" -ForegroundColor Yellow
Write-Host "Branch:         $Branch" -ForegroundColor Yellow
Write-Host "Notify To:      $NotifyTo" -ForegroundColor Yellow
Write-Host ""

# 步驟 1: 取得 Jenkins Crumb (CSRF protection)
Write-Host "[1/4] 取得 Jenkins Crumb..." -ForegroundColor Green
try {
    $crumbUrl = "$JenkinsUrl/crumbIssuer/api/json"
    $crumbResponse = Invoke-RestMethod -Uri $crumbUrl -Headers $headers -Method Get
    $crumbField = $crumbResponse.crumbRequestField
    $crumb = $crumbResponse.crumb
    
    # 加入 Crumb 到 headers
    $headers[$crumbField] = $crumb
    
    Write-Host "  ✓ Crumb 取得成功" -ForegroundColor Green
} catch {
    Write-Host "  ⚠ 無法取得 Crumb (可能 Jenkins 未啟用 CSRF protection)" -ForegroundColor Yellow
    Write-Host "  錯誤: $($_.Exception.Message)" -ForegroundColor Yellow
}

# 步驟 2: 觸發 Pipeline 構建
Write-Host "[2/4] 觸發 Pipeline 構建..." -ForegroundColor Green
try {
    # 建立參數
    $params = @{
        "TARGET_REPO" = $TargetRepo
        "BRANCH" = $Branch
        "NOTIFY_TO" = $NotifyTo
    }
    
    # 轉換為 URL encoded form data
    $body = ($params.GetEnumerator() | ForEach-Object { 
        "json={`"parameter`":[{`"name`":`"$($_.Key)`",`"value`":`"$($_.Value)`"}]}"
    }) -join "&"
    
    # 觸發構建
    $buildUrl = "$JenkinsUrl/job/$JobName/buildWithParameters"
    $buildResponse = Invoke-WebRequest -Uri $buildUrl -Headers $headers -Method Post -Body $body -UseBasicParsing
    
    if ($buildResponse.StatusCode -eq 201) {
        Write-Host "  ✓ Pipeline 觸發成功" -ForegroundColor Green
        
        # 從 Location header 取得 queue item URL
        $queueUrl = $buildResponse.Headers['Location']
        Write-Host "  Queue URL: $queueUrl" -ForegroundColor Gray
    } else {
        throw "觸發失敗: HTTP $($buildResponse.StatusCode)"
    }
} catch {
    Write-Host "  ✗ 觸發失敗" -ForegroundColor Red
    Write-Host "  錯誤: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# 步驟 3: 等待 queue item 轉換為 build
Write-Host "[3/4] 等待構建開始..." -ForegroundColor Green
$buildNumber = $null
$maxWaitTime = 60  # 最多等待 60 秒
$waitedTime = 0

while ($buildNumber -eq $null -and $waitedTime -lt $maxWaitTime) {
    try {
        Start-Sleep -Seconds 2
        $waitedTime += 2
        
        $queueItemResponse = Invoke-RestMethod -Uri "$queueUrl/api/json" -Headers $headers -Method Get
        
        if ($queueItemResponse.executable) {
            $buildNumber = $queueItemResponse.executable.number
            $buildUrl = $queueItemResponse.executable.url
            Write-Host "  ✓ 構建已開始: #$buildNumber" -ForegroundColor Green
            Write-Host "  Build URL: $buildUrl" -ForegroundColor Gray
        } else {
            Write-Host "  ⏳ 等待中... ($waitedTime/$maxWaitTime 秒)" -ForegroundColor Yellow
        }
    } catch {
        Write-Host "  ⚠ 查詢 queue 失敗: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

if ($buildNumber -eq $null) {
    Write-Host "  ⚠ 超時: 構建未在 $maxWaitTime 秒內開始" -ForegroundColor Yellow
    Write-Host "  請手動檢查 Jenkins: $JenkinsUrl/job/$JobName" -ForegroundColor Yellow
    exit 0
}

# 步驟 4: 等待構建完成 (如果指定)
if ($WaitForCompletion) {
    Write-Host "[4/4] 等待構建完成..." -ForegroundColor Green
    
    $buildApiUrl = "$JenkinsUrl/job/$JobName/$buildNumber/api/json"
    $isBuilding = $true
    
    while ($isBuilding) {
        try {
            Start-Sleep -Seconds $PollInterval
            
            $buildInfo = Invoke-RestMethod -Uri $buildApiUrl -Headers $headers -Method Get
            $isBuilding = $buildInfo.building
            
            if ($isBuilding) {
                $duration = [math]::Round($buildInfo.duration / 1000)
                Write-Host "  ⏳ 構建中... (已執行 $duration 秒)" -ForegroundColor Yellow
            } else {
                $result = $buildInfo.result
                $duration = [math]::Round($buildInfo.duration / 1000)
                
                Write-Host ""
                Write-Host "========================================" -ForegroundColor Cyan
                Write-Host "構建完成" -ForegroundColor Cyan
                Write-Host "========================================" -ForegroundColor Cyan
                Write-Host "Build Number:   #$buildNumber" -ForegroundColor White
                Write-Host "Result:         $result" -ForegroundColor $(if ($result -eq "SUCCESS") { "Green" } else { "Red" })
                Write-Host "Duration:       $duration 秒" -ForegroundColor White
                Write-Host "Console Log:    $buildUrl/console" -ForegroundColor Gray
                Write-Host ""
                
                if ($result -eq "SUCCESS") {
                    Write-Host "✓ 構建成功!" -ForegroundColor Green
                    exit 0
                } else {
                    Write-Host "✗ 構建失敗!" -ForegroundColor Red
                    Write-Host "請查看 console log: $buildUrl/console" -ForegroundColor Yellow
                    exit 1
                }
            }
        } catch {
            Write-Host "  ⚠ 查詢構建狀態失敗: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
} else {
    Write-Host "[4/4] 跳過等待 (使用 -WaitForCompletion 參數來等待完成)" -ForegroundColor Gray
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "構建已觸發" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "Build Number:   #$buildNumber" -ForegroundColor White
    Write-Host "Build URL:      $buildUrl" -ForegroundColor Gray
    Write-Host "Console Log:    $buildUrl/console" -ForegroundColor Gray
    Write-Host ""
    Write-Host "✓ 完成!" -ForegroundColor Green
}
