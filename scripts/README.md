# Jenkins Pipeline 觸發腳本

## 概述

此目錄包含透過 Jenkins REST API 觸發 QSE → GCM 自動化掃描 Pipeline 的腳本。

## 腳本說明

### `trigger-jenkins-pipeline.ps1`

PowerShell 腳本,用於觸發 Jenkins Pipeline 構建。

**主要功能:**
- ✅ 透過 REST API 觸發參數化構建
- ✅ 自動處理 Jenkins CSRF protection (Crumb)
- ✅ 支援等待構建完成
- ✅ 即時顯示構建狀態
- ✅ 提供詳細的錯誤訊息

## 使用方式

### 前置需求

1. **Jenkins API Token**
   - 登入 Jenkins
   - 點擊右上角使用者名稱 → Configure
   - 找到 "API Token" 區塊
   - 點擊 "Add new Token" 並複製 token

2. **PowerShell 5.1+** (Windows 內建) 或 **PowerShell Core 7+**

### 基本用法

```powershell
# 觸發構建 (不等待完成)
.\trigger-jenkins-pipeline.ps1 `
    -JenkinsUrl "http://jenkins.example.com:8080" `
    -JobName "qse-gcm-scan" `
    -Username "your-username" `
    -ApiToken "your-api-token" `
    -TargetRepo "https://git.example.com/project/insecure-bank.git" `
    -Branch "main" `
    -NotifyTo "security@example.com"
```

### 等待構建完成

```powershell
# 觸發並等待完成 (適合 CI/CD 整合)
.\trigger-jenkins-pipeline.ps1 `
    -JenkinsUrl "http://jenkins.example.com:8080" `
    -JobName "qse-gcm-scan" `
    -Username "your-username" `
    -ApiToken "your-api-token" `
    -TargetRepo "https://git.example.com/project/backend-service.git" `
    -WaitForCompletion
```

### 自訂輪詢間隔

```powershell
# 每 5 秒檢查一次構建狀態
.\trigger-jenkins-pipeline.ps1 `
    -JenkinsUrl "http://jenkins.example.com:8080" `
    -JobName "qse-gcm-scan" `
    -Username "your-username" `
    -ApiToken "your-api-token" `
    -TargetRepo "https://git.example.com/project/frontend-app.git" `
    -WaitForCompletion `
    -PollInterval 5
```

## 參數說明

| 參數 | 必填 | 預設值 | 說明 |
|------|------|--------|------|
| `JenkinsUrl` | ✅ | - | Jenkins 伺服器 URL |
| `JobName` | ✅ | - | Jenkins Job 名稱 |
| `Username` | ✅ | - | Jenkins 使用者名稱 |
| `ApiToken` | ✅ | - | Jenkins API Token |
| `TargetRepo` | ✅ | - | 要掃描的 Git repository URL |
| `Branch` | ❌ | `main` | 要掃描的分支 |
| `NotifyTo` | ❌ | `team@example.com` | 通知收件人 Email |
| `WaitForCompletion` | ❌ | `false` | 是否等待構建完成 |
| `PollInterval` | ❌ | `10` | 輪詢構建狀態的間隔秒數 |

## 輸出範例

### 成功觸發

```
========================================
Jenkins Pipeline 觸發工具
========================================

Jenkins URL:    http://jenkins.example.com:8080
Job Name:       qse-gcm-scan
Target Repo:    https://git.example.com/project/insecure-bank.git
Branch:         main
Notify To:      security@example.com

[1/4] 取得 Jenkins Crumb...
  ✓ Crumb 取得成功
[2/4] 觸發 Pipeline 構建...
  ✓ Pipeline 觸發成功
  Queue URL: http://jenkins.example.com:8080/queue/item/123/
[3/4] 等待構建開始...
  ✓ 構建已開始: #42
  Build URL: http://jenkins.example.com:8080/job/qse-gcm-scan/42/
[4/4] 跳過等待 (使用 -WaitForCompletion 參數來等待完成)

========================================
構建已觸發
========================================
Build Number:   #42
Build URL:      http://jenkins.example.com:8080/job/qse-gcm-scan/42/
Console Log:    http://jenkins.example.com:8080/job/qse-gcm-scan/42/console

✓ 完成!
```

### 等待完成 (成功)

```
[4/4] 等待構建完成...
  ⏳ 構建中... (已執行 30 秒)
  ⏳ 構建中... (已執行 60 秒)
  ⏳ 構建中... (已執行 90 秒)

========================================
構建完成
========================================
Build Number:   #42
Result:         SUCCESS
Duration:       120 秒
Console Log:    http://jenkins.example.com:8080/job/qse-gcm-scan/42/console

✓ 構建成功!
```

### 等待完成 (失敗)

```
[4/4] 等待構建完成...
  ⏳ 構建中... (已執行 30 秒)

========================================
構建完成
========================================
Build Number:   #43
Result:         FAILURE
Duration:       45 秒
Console Log:    http://jenkins.example.com:8080/job/qse-gcm-scan/43/console

✗ 構建失敗!
請查看 console log: http://jenkins.example.com:8080/job/qse-gcm-scan/43/console
```

## 整合範例

### 在 CI/CD Pipeline 中使用

```yaml
# GitHub Actions 範例
name: Trigger QSE Scan
on:
  push:
    branches: [main]

jobs:
  trigger-scan:
    runs-on: windows-latest
    steps:
      - name: Trigger Jenkins Pipeline
        run: |
          .\scripts\trigger-jenkins-pipeline.ps1 `
            -JenkinsUrl "${{ secrets.JENKINS_URL }}" `
            -JobName "qse-gcm-scan" `
            -Username "${{ secrets.JENKINS_USER }}" `
            -ApiToken "${{ secrets.JENKINS_TOKEN }}" `
            -TargetRepo "${{ github.repository }}" `
            -Branch "${{ github.ref_name }}" `
            -WaitForCompletion
```

```yaml
# GitLab CI 範例
trigger-qse-scan:
  stage: security
  script:
    - pwsh -File scripts/trigger-jenkins-pipeline.ps1
        -JenkinsUrl "$JENKINS_URL"
        -JobName "qse-gcm-scan"
        -Username "$JENKINS_USER"
        -ApiToken "$JENKINS_TOKEN"
        -TargetRepo "$CI_PROJECT_URL"
        -Branch "$CI_COMMIT_REF_NAME"
        -WaitForCompletion
  only:
    - main
    - develop
```

### 批次掃描多個 Repositories

```powershell
# scan-multiple-repos.ps1
$repos = @(
    "https://git.example.com/project/backend-service.git",
    "https://git.example.com/project/frontend-app.git",
    "https://git.example.com/project/mobile-app.git"
)

foreach ($repo in $repos) {
    Write-Host "觸發掃描: $repo" -ForegroundColor Cyan
    
    .\trigger-jenkins-pipeline.ps1 `
        -JenkinsUrl "http://jenkins.example.com:8080" `
        -JobName "qse-gcm-scan" `
        -Username "admin" `
        -ApiToken $env:JENKINS_TOKEN `
        -TargetRepo $repo `
        -Branch "main"
    
    # 等待 30 秒再觸發下一個 (避免 Jenkins 過載)
    Start-Sleep -Seconds 30
}
```

### 排程定期掃描

```powershell
# Windows Task Scheduler 範例
# 建立每日凌晨 2:00 執行的排程任務

$action = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-File C:\scripts\trigger-jenkins-pipeline.ps1 -JenkinsUrl 'http://jenkins.local:8080' -JobName 'qse-gcm-scan' -Username 'admin' -ApiToken 'your-token' -TargetRepo 'https://git.example.com/project/app.git'"

$trigger = New-ScheduledTaskTrigger -Daily -At 2am

Register-ScheduledTask `
    -TaskName "QSE Daily Scan" `
    -Action $action `
    -Trigger $trigger `
    -Description "每日自動觸發 QSE 掃描"
```

## 故障排除

### 問題: 401 Unauthorized

**原因:** API Token 無效或過期

**解決方法:**
1. 重新產生 Jenkins API Token
2. 確認使用者名稱正確
3. 檢查 Jenkins 是否啟用了額外的認證機制

### 問題: 403 Forbidden

**原因:** 使用者沒有觸發構建的權限

**解決方法:**
1. 確認使用者有 "Build" 權限
2. 檢查 Jenkins 的 Authorization Strategy
3. 聯絡 Jenkins 管理員授予權限

### 問題: 404 Not Found

**原因:** Job 名稱錯誤或不存在

**解決方法:**
1. 確認 Job 名稱拼寫正確 (區分大小寫)
2. 檢查 Job 是否在 folder 中 (使用 `folder/job-name` 格式)
3. 確認 Job 已建立且可見

### 問題: Crumb 取得失敗

**原因:** Jenkins 未啟用 CSRF protection 或網路問題

**解決方法:**
- 這是警告而非錯誤,腳本會繼續執行
- 如果後續步驟失敗,檢查網路連線
- 確認 Jenkins URL 正確

### 問題: 構建一直在 Queue 中

**原因:** Jenkins executor 全滿或 node offline

**解決方法:**
1. 檢查 Jenkins 的 Build Queue
2. 確認有可用的 executor
3. 檢查 node 狀態
4. 等待其他構建完成

## 安全建議

1. **不要將 API Token 寫死在腳本中**
   ```powershell
   # ❌ 不好
   $ApiToken = "11234567890abcdef"
   
   # ✅ 好
   $ApiToken = $env:JENKINS_TOKEN
   ```

2. **使用環境變數或 Secrets 管理**
   ```powershell
   # 設定環境變數
   $env:JENKINS_TOKEN = "your-token"
   
   # 使用
   .\trigger-jenkins-pipeline.ps1 `
       -ApiToken $env:JENKINS_TOKEN `
       ...
   ```

3. **定期輪換 API Token**
   - 建議每 90 天更換一次
   - 使用完畢後撤銷舊 token

4. **限制 Token 權限**
   - 只授予必要的權限
   - 考慮使用專用的 service account

## 進階用法

### 取得構建 Console Log

```powershell
# 取得最新構建的 console log
$buildNumber = 42
$consoleUrl = "$JenkinsUrl/job/$JobName/$buildNumber/consoleText"
$log = Invoke-RestMethod -Uri $consoleUrl -Headers $headers
Write-Host $log
```

### 取得構建參數

```powershell
# 取得構建使用的參數
$buildApiUrl = "$JenkinsUrl/job/$JobName/$buildNumber/api/json"
$buildInfo = Invoke-RestMethod -Uri $buildApiUrl -Headers $headers
$buildInfo.actions | Where-Object { $_._class -eq "hudson.model.ParametersAction" } | 
    Select-Object -ExpandProperty parameters
```

### 停止執行中的構建

```powershell
# 停止構建
$stopUrl = "$JenkinsUrl/job/$JobName/$buildNumber/stop"
Invoke-RestMethod -Uri $stopUrl -Headers $headers -Method Post
```

## 相關文件

- [Jenkins REST API 文件](https://www.jenkins.io/doc/book/using/remote-access-api/)
- [完整 Pipeline 規劃](../docs/qse-gcm-pipeline-plan.md)
- [故障排除指南](../docs/troubleshooting.md)

## 版本歷史

- **v1.0.0** (2026-05-07): 初始版本
  - 支援參數化構建觸發
  - 支援等待構建完成
  - 自動處理 CSRF protection

## 授權

內部專案,僅供公司內部使用。
