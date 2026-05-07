# Jenkins 設定指南

## 架構概覽

```
┌─────────────────────────────────────────────────────────────┐
│                     Jenkins Master (Linux)                  │
│  - 接收 REST API 觸發請求                                    │
│  - 管理 Pipeline 執行                                        │
│  - 發送 Email 通知                                           │
└────────────────────┬────────────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────────────┐
│                     Jenkins Agent (Linux)                   │
│  - 執行 Pipeline stages                                      │
│  - SSH 到 QSE Windows                                        │
│  - 呼叫 GCM REST API                                         │
└────────┬───────────────────────────────┬────────────────────┘
         │                               │
         │ SSH                           │ HTTPS
         ▼                               ▼
┌──────────────────────┐      ┌──────────────────────┐
│  QSE Windows         │      │  GCM Server          │
│  10.107.85.xxx       │      │  10.107.85.165:31443 │
│  - QSE CLI 2.2.4     │      │  - REST API          │
│  - OpenSSH Server    │      │  - Keycloak Auth     │
└──────────────────────┘      └──────────────────────┘
```

## 前置需求

### 1. Jenkins Master/Agent

**必要 Plugins:**
- Pipeline Plugin
- Email Extension Plugin
- SSH Pipeline Steps Plugin
- Credentials Plugin
- Git Plugin

**安裝方式:**
```bash
# 透過 Jenkins CLI 安裝
java -jar jenkins-cli.jar -s http://jenkins:8080/ install-plugin \
    workflow-aggregator \
    email-ext \
    ssh-steps \
    credentials \
    git
```

或透過 Jenkins UI:
1. Manage Jenkins → Manage Plugins
2. Available tab → 搜尋並勾選上述 plugins
3. Install without restart

### 2. QSE Windows 主機

**必要軟體:**
- IBM QSE 2.2.4 CLI
- OpenSSH Server (Windows 10+ 內建)
- Git Bash (選用,但建議安裝)

**啟用 OpenSSH Server:**
```powershell
# 以管理員身份執行
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Start-Service sshd
Set-Service -Name sshd -StartupType 'Automatic'

# 允許防火牆
New-NetFirewallRule -Name sshd -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22
```

**測試 SSH 連線:**
```bash
# 從 Jenkins Agent 測試
ssh user@10.107.85.xxx "echo 'SSH works'"
```

### 3. GCM Server

**確認事項:**
- ✅ GCM 2.0.0+ 已安裝
- ✅ Keycloak 認證已設定
- ✅ Import profiles 功能已啟用
- ✅ API 可從 Jenkins Agent 存取

**測試 API 連線:**
```bash
# 從 Jenkins Agent 測試
curl -k https://10.107.85.165:31443/ibm/api/v2/health
```

## Jenkins 設定步驟

### Step 1: 建立 Credentials

#### 1.1 QSE SSH Credentials

1. 進入 Jenkins → Manage Jenkins → Manage Credentials
2. 選擇 (global) domain
3. Add Credentials
4. 設定:
   - Kind: `Username with password`
   - Scope: `Global`
   - Username: `qse-windows-user`
   - Password: `your-password`
   - ID: `qse-ssh-user`
   - Description: `QSE Windows SSH credentials`

#### 1.2 GCM Keycloak Credentials

1. Add Credentials
2. 設定:
   - Kind: `Username with password`
   - Scope: `Global`
   - Username: `gcm-admin` (或您的 GCM 使用者)
   - Password: `your-gcm-password`
   - ID: `gcm-keycloak`
   - Description: `GCM Keycloak authentication`

#### 1.3 GCM Client Secret

1. Add Credentials
2. 設定:
   - Kind: `Secret text`
   - Scope: `Global`
   - Secret: `your-client-secret`
   - ID: `gcm-client-secret`
   - Description: `GCM client secret for API access`

#### 1.4 Git Credentials (如果是 private repo)

1. Add Credentials
2. 設定:
   - Kind: `Username with password` 或 `SSH Username with private key`
   - Scope: `Global`
   - ID: `git-credentials`
   - Description: `Git repository access`

### Step 2: 設定 Jenkins Agent

#### 2.1 安裝必要工具 (在 Linux Agent 上)

```bash
# 安裝 sshpass (用於 SSH 密碼認證)
sudo apt-get update
sudo apt-get install -y sshpass

# 安裝 curl (通常已安裝)
sudo apt-get install -y curl

# 安裝 jq (JSON 處理)
sudo apt-get install -y jq
```

#### 2.2 設定 Agent Label

1. Manage Jenkins → Manage Nodes and Clouds
2. 選擇您的 Agent
3. Configure
4. Labels: 加入 `linux`
5. Save

### Step 3: 建立 Pipeline Job

#### 3.1 建立新 Job

1. Jenkins Dashboard → New Item
2. 輸入名稱: `qse-gcm-scan`
3. 選擇: `Pipeline`
4. OK

#### 3.2 設定 Job

**General:**
- ✅ This project is parameterized (已在 Jenkinsfile 中定義)
- ✅ Discard old builds: 保留 30 個

**Pipeline:**
- Definition: `Pipeline script from SCM`
- SCM: `Git`
- Repository URL: `https://your-git-server/qse-gcm-jenkins-automation.git`
- Credentials: 選擇 git credentials (如果需要)
- Branch: `*/main`
- Script Path: `Jenkinsfile`

或直接使用 Pipeline script:
- Definition: `Pipeline script`
- Script: 貼上 Jenkinsfile 內容

#### 3.3 設定 Email 通知

1. Manage Jenkins → Configure System
2. 找到 "Extended E-mail Notification"
3. 設定:
   - SMTP server: `smtp.example.com`
   - SMTP Port: `587` (或 25, 465)
   - Use SMTP Authentication: ✅
   - User Name: `jenkins@example.com`
   - Password: `your-smtp-password`
   - Use SSL: ✅ (如果需要)
   - Default Content Type: `HTML (text/html)`

4. 測試 Email:
   - Test configuration by sending test e-mail
   - Test e-mail recipient: `your-email@example.com`
   - Test configuration

### Step 4: 修改 Jenkinsfile 環境變數

編輯 `Jenkinsfile`,修改以下變數:

```groovy
environment {
    // ⚠️ 修改為實際的 QSE Windows IP
    QSE_HOST = '10.107.85.xxx'
    
    // ⚠️ 確認 QSE CLI 路徑
    QSE_CLI_PATH = '/c/Downloads/IBM QSE 2.2.4/IBM_QSE_2.2.4_CLI_EN'
    
    // ⚠️ 確認 GCM 主機和 port
    GCM_HOST = '10.107.85.165:31443'
    
    // ⚠️ 確認 QSE 輸出目錄 (Windows 路徑)
    QSE_OUTPUT_DIR = '/c/temp/qse-output'
}
```

### Step 5: 測試 Pipeline

#### 5.1 手動觸發測試

1. 進入 `qse-gcm-scan` job
2. Build with Parameters
3. 填入參數:
   - TARGET_REPO: `https://github.com/example/test-repo.git`
   - BRANCH: `main`
   - NOTIFY_TO: `your-email@example.com`
   - SCAN_TYPE: `discovery`
4. Build

#### 5.2 透過 REST API 觸發測試

```powershell
# 使用 trigger-jenkins-pipeline.ps1
.\scripts\trigger-jenkins-pipeline.ps1 `
    -JenkinsUrl "http://jenkins.example.com:8080" `
    -JobName "qse-gcm-scan" `
    -Username "admin" `
    -ApiToken "your-api-token" `
    -TargetRepo "https://github.com/example/test-repo.git" `
    -WaitForCompletion
```

## 故障排除

### 問題 1: SSH 連線失敗

**錯誤訊息:**
```
Permission denied (publickey,password)
```

**解決方法:**
1. 確認 QSE Windows OpenSSH Server 正在執行
2. 確認 Jenkins credentials 正確
3. 測試手動 SSH 連線:
   ```bash
   ssh user@10.107.85.xxx
   ```
4. 檢查 Windows 防火牆設定

### 問題 2: sshpass 找不到

**錯誤訊息:**
```
sshpass: command not found
```

**解決方法:**
```bash
# 在 Jenkins Agent 上安裝
sudo apt-get install -y sshpass
```

### 問題 3: GCM API 401 Unauthorized

**錯誤訊息:**
```
HTTP 401 Unauthorized
```

**解決方法:**
1. 確認 GCM Keycloak credentials 正確
2. 確認 client secret 正確
3. 測試手動取得 token:
   ```bash
   curl -k -X POST \
       'https://10.107.85.165:31443/auth/realms/gcm/protocol/openid-connect/token' \
       -H 'Content-Type: application/x-www-form-urlencoded' \
       -d 'grant_type=password' \
       -d 'client_id=gcm-client' \
       -d 'client_secret=YOUR_SECRET' \
       -d 'username=YOUR_USER' \
       -d 'password=YOUR_PASS'
   ```

### 問題 4: QSE CLI 找不到

**錯誤訊息:**
```
./cli.sh: No such file or directory
```

**解決方法:**
1. 確認 QSE CLI 路徑正確
2. 在 QSE Windows 上測試:
   ```bash
   cd '/c/Downloads/IBM QSE 2.2.4/IBM_QSE_2.2.4_CLI_EN'
   ls -la cli.sh
   ```
3. 修改 Jenkinsfile 中的 `QSE_CLI_PATH`

### 問題 5: Email 通知未收到

**解決方法:**
1. 檢查 Jenkins Email Extension 設定
2. 測試 SMTP 連線
3. 檢查垃圾郵件資料夾
4. 查看 Jenkins console log 中的 email 錯誤訊息

## 安全建議

### 1. Credentials 管理

- ✅ 使用 Jenkins Credentials Store
- ✅ 不要將密碼寫死在 Jenkinsfile
- ✅ 定期輪換密碼和 API tokens
- ✅ 使用最小權限原則

### 2. 網路安全

- ✅ 限制 Jenkins Agent 只能存取必要的主機
- ✅ 使用 VPN 或 private network
- ✅ 啟用 GCM HTTPS (已啟用)
- ✅ 考慮使用 SSH key 而非密碼

### 3. Pipeline 安全

- ✅ 限制誰可以修改 Jenkinsfile
- ✅ Code review 所有 Pipeline 變更
- ✅ 使用 Git 版本控制
- ✅ 啟用 Jenkins 的 Script Security

## 維護建議

### 定期檢查

- 每月檢查 Jenkins plugins 更新
- 每季檢查 QSE CLI 版本
- 每季檢查 GCM API 版本
- 每月檢查 credentials 是否過期

### 監控

- 設定 Jenkins build 失敗告警
- 監控 QSE Windows 磁碟空間
- 監控 GCM API 回應時間
- 追蹤掃描成功率

### 備份

- 定期備份 Jenkins configuration
- 備份 Jenkinsfile 到 Git
- 備份 QSE 掃描結果 (選用)

## 進階設定

### 1. 使用 SSH Key 認證

```bash
# 在 Jenkins Agent 上產生 SSH key
ssh-keygen -t rsa -b 4096 -f ~/.ssh/qse_rsa

# 複製 public key 到 QSE Windows
ssh-copy-id -i ~/.ssh/qse_rsa.pub user@10.107.85.xxx

# 在 Jenkins 中使用 SSH key credential
# Kind: SSH Username with private key
```

### 2. 平行執行多個掃描

```groovy
stage('Run QSE Scan') {
    parallel {
        stage('Discovery Scan') {
            steps {
                // discovery scan
            }
        }
        stage('Analytics Scan') {
            steps {
                // analytics scan
            }
        }
    }
}
```

### 3. 整合 Slack 通知

```groovy
post {
    success {
        slackSend(
            color: 'good',
            message: "QSE Scan completed: ${REPO_NAME}"
        )
    }
}
```

## 相關文件

- [Jenkinsfile 說明](../Jenkinsfile)
- [REST API 觸發腳本](../scripts/README.md)
- [完整規劃文檔](qse-gcm-pipeline-plan.md)
- [故障排除指南](troubleshooting.md)

## 聯絡方式

- 技術支援: devops-team@example.com
- Jenkins 管理員: jenkins-admin@example.com
- 安全團隊: security-team@example.com
