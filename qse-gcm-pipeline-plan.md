# QSE → GCM 自動化掃描 Pipeline 規劃

> **目的**:透過 Jenkins 自動化執行 IBM Quantum Safe Explorer (QSE) 程式碼掃描,並將結果匯入 IBM Guardium Cryptography Manager (GCM),通知採用 SMTP email,以 DevSecOps 角度設計。
>
> **撰寫脈絡**:此規劃源自實際踩坑後的修正版本,核心觀念是「設計用 AI/MCP,執行用寫死的 REST」,避免 LLM 推理不確定性影響生產流程。

---

## 1. 主機與元件對應

```
┌──────────────────┐    ┌──────────────────┐    ┌──────────────────┐
│  IBM Bob         │    │  IBM QSE         │    │  IBM GCM         │
│  (Windows)       │    │  (Windows)       │    │  (Linux)         │
│                  │    │                  │    │                  │
│  DevSecOps 副駕  │    │  CLI: cli.sh     │    │  REST API +      │
│  (對話/設計用)   │    │  產生原生 JSON   │    │  Web UI          │
└──────────────────┘    └──────────────────┘    └──────────────────┘
         ↑                       ↑                       ↑
         │                       │                       │
         │ MCP 連線              │ SSH 觸發掃描          │ HTTPS REST
         │ (設計階段)            │                       │
         │                       │                       │
         └───────────────────────┴───────────────────────┘
                                 │
                       ┌─────────┴─────────┐
                       │  Jenkins          │
                       │  (排程觸發 +      │
                       │   執行協調)       │
                       └───────────────────┘
```

### 元件職責

| 元件 | 職責 | 不該做的事 |
|------|------|------------|
| **IBM Bob** | 設計 Jenkinsfile、查詢 GCM 狀態、解釋概念 | 親自下場跑 production pipeline 步驟 |
| **IBM QSE CLI** | 在 Windows 主機上掃描程式碼,產出原生 JSON | (純執行工具) |
| **IBM GCM** | 接收 findings、儲存資產、產出 dashboard | (核心儲存平台) |
| **Jenkins** | 排程、SSH 到 QSE、curl 到 GCM、發送通知 | 不要透過 MCP 執行(直接 REST) |
| **SMTP** | 通知執行結果(成功摘要 / 失敗排查指引) | (PoC 階段唯一通知管道) |

---

## 2. 兩層架構:設計 vs 執行

這份規劃的核心觀念,**這兩層必須分清楚**:

### Layer 1:設計階段(MCP 主場)

```
你 ↔ Bob (透過 MCP)
       ├─ GCM MCP:查現有 import profiles、policies
       ├─ Jenkins MCP:看現有 jobs、產生新 job 設定
       ├─ Git MCP:commit Jenkinsfile、開 PR
       └─ Filesystem MCP:在本地產生腳本檔案

→ 產出:Jenkinsfile + 上傳腳本 + 通知設定
→ 人類 review & merge
```

**MCP 在這層完全合理,因為:**
- 模糊需求(自然語言)→ 具體產物(Jenkinsfile)是 LLM 強項
- 失敗成本低(產生的東西人類會 review)
- 屬於低頻、互動式操作

### Layer 2:執行階段(REST 主場)

```
Jenkins (cron 凌晨 2 點觸發)
   │
   ├─ SSH → QSE Windows: cli.sh 掃描
   ├─ curl → GCM Linux: upload findings
   ├─ poll → GCM: run-status 輪詢確認
   └─ SMTP → 發送結果通知
```

**MCP 不該介入這層,因為:**
- LLM 推理可能猜錯 endpoint(已踩過坑)
- LLM 可能誤解錯誤訊息(已踩過坑)
- CI/CD 需要可重現、可追蹤、可重試
- 每次跑都吃 LLM token,成本浪費

**口訣**:確定性留給機器,模糊性留給 AI。

---

## 3. 通知策略(SMTP-only PoC)

### 為什麼選 SMTP

1. 公司環境 100% 都有 SMTP,不像 Slack/Jira 還要看公司用哪套
2. Email 給誰都能收,不用每個收件人都註冊第三方平台帳號
3. 少一個 MCP server / OAuth 整合要維護
4. PoC 階段只需驗證「跑了沒、成功還失敗」

### 通知設計

#### ✅ 成功通知(每次發,給訂閱者)

```
Subject: [GCM-Scan] ✅ {repo-name} 掃描完成 ({timestamp})

掃描結果摘要:
─────────────────────
Repository:      insecure-bank-master
Branch:          main
Commit:          a1b2c3d
Scan duration:   12 分 34 秒

QSE findings:
  - API discoveries:    99 個
  - Crypto inventory:   12 個

GCM import status:
  - Discovery profile:  ✅ Success (run-id: abc-123)
  - Analytics profile:  ✅ Success (run-id: def-456)

詳細結果:
https://gcm.your.domain/inventory?repo={repo-name}

Jenkins build:
http://jenkins.your.domain/job/qse-scan/{build-number}/
```

#### ❌ 失敗通知(只在失敗時發,給負責人)

```
Subject: [GCM-Scan] ❌ {repo-name} 掃描失敗 ({timestamp})

失敗階段:        GCM Import (Step 2 - Transformation)

錯誤訊息:
─────────────────────
HTTP 200 OK,但 run-status 回報:
  status: FAILED
  message: "No assets found. Please check data quality report."
  run-id: xyz-789

可能原因:
  - QSE CLI 輸出的 JSON schema 與 GCM 期待的不符
  - 上傳的檔案 0 records

建議排查:
  1. 檢查 /var/log/qse-scan/{date}/findings.json 是否有內容
  2. 連到 GCM 下載 data quality report:
     https://gcm.your.domain/import-profiles/run/xyz-789/report
  3. 對照 QSE CLI 版本(目前: 2.2.4)

Jenkins build (含 console log):
http://jenkins.your.domain/job/qse-scan/{build-number}/console
```

**設計原則**:失敗通知必須直接告訴收件人「下一步該查什麼、點哪裡」,不要讓人摸索。

### 擴充點(之後可選)

把通知邏輯抽成 shared library function:

```groovy
// vars/notifyResult.groovy
def call(Map config) {
    // SMTP(預設)
    sendEmailNotification(config)
    
    // Slack(可選)
    if (params.NOTIFY_SLACK) {
        sendSlackNotification(config)
    }
    
    // Jira(可選,失敗時建 ticket)
    if (config.status == 'FAILED' && params.CREATE_JIRA_TICKET) {
        createJiraTicket(config)
    }
    
    // Redmine(可選)
    if (params.NOTIFY_REDMINE) {
        createRedmineIssue(config)
    }
}
```

主 pipeline 只呼叫 `notifyResult([status: 'SUCCESS', details: ...])`,**升級通知不需動主流程**。

---

## 4. Jenkinsfile 骨架

```groovy
pipeline {
    agent any
    
    parameters {
        string(name: 'TARGET_REPO', defaultValue: '', description: 'Git repo URL')
        string(name: 'BRANCH', defaultValue: 'main', description: 'Branch')
    }
    
    environment {
        REPO_NAME    = 'insecure-bank-master'
        QSE_HOST     = 'qse-windows.your.domain'
        GCM_HOST     = '10.107.85.165:31443'
        GCM_PV_PATH  = '/ibm/pv'
        NOTIFY_TO    = 'george@your.domain,security-team@your.domain'
        
        QSE_USER          = credentials('qse-ssh-user')
        KEYCLOAK_CREDS    = credentials('gcm-keycloak')
        GCM_CLIENT_SECRET = credentials('gcm-client-secret')
    }
    
    stages {
        stage('Checkout') {
            steps {
                git branch: params.BRANCH, url: params.TARGET_REPO
            }
        }
        
        stage('Compile') {
            steps {
                // Java 專案需要編出 class 檔給 -cf 用
                sh 'mvn compile dependency:copy-dependencies'
            }
        }
        
        stage('Run QSE Scans on Windows host') {
            steps {
                // 把原始碼 + class 檔送到 QSE Windows 主機
                sh '''
                    scp -r ./target/classes ${QSE_USER}@${QSE_HOST}:/c/qse-workspace/
                    scp -r ./src ${QSE_USER}@${QSE_HOST}:/c/qse-workspace/
                '''
                
                // 透過 SSH 在 Windows 上跑 CLI(Win10+ 內建 OpenSSH Server)
                sh '''
                    # API discovery 掃描
                    ssh ${QSE_USER}@${QSE_HOST} "cd /c/qse-cli && ./cli.sh \
                        -i /c/qse-workspace/src \
                        -l .java \
                        -o /c/qse-workspace/output_discovery"
                    
                    # Cryptography analysis 掃描(-da 旗標)
                    ssh ${QSE_USER}@${QSE_HOST} "cd /c/qse-cli && ./cli.sh \
                        -i /c/qse-workspace/src \
                        -l .java \
                        -cf '/c/qse-workspace/target/classes;/c/qse-workspace/target/dependency' \
                        -da \
                        -o /c/qse-workspace/output_analytics"
                '''
                
                // 把結果拉回 Jenkins agent
                sh '''
                    mkdir -p ./qse_results
                    scp ${QSE_USER}@${QSE_HOST}:/c/qse-workspace/output_discovery/*.json ./qse_results/
                    scp ${QSE_USER}@${QSE_HOST}:/c/qse-workspace/output_analytics/*.json ./qse_results/
                '''
            }
        }
        
        stage('Upload to GCM') {
            steps {
                script {
                    // 1. 拿 Keycloak token
                    def token = sh(
                        script: '''curl -sk -X POST \
                            "https://${GCM_HOST}/auth/realms/gcmrealm/protocol/openid-connect/token" \
                            -H "Content-Type: application/x-www-form-urlencoded" \
                            -d "username=${KEYCLOAK_CREDS_USR}" \
                            -d "password=${KEYCLOAK_CREDS_PSW}" \
                            -d "grant_type=password" \
                            -d "client_id=gcmclient" \
                            -d "client_secret=${GCM_CLIENT_SECRET}" \
                            | jq -r .access_token''',
                        returnStdout: true
                    ).trim()
                    
                    env.GCM_TOKEN = token
                    
                    // 2. 上傳 discovery findings
                    def discoveryResp = sh(
                        script: """curl -sk -X POST \
                            'https://${GCM_HOST}${GCM_PV_PATH}/api/v1/upload-qse-findings/discovery?repositoryUrl=${REPO_NAME}' \
                            -H 'Authorization: Bearer ${token}' \
                            -F 'file=@./qse_results/quantum_safe_api_discovery_findings.json'""",
                        returnStdout: true
                    ).trim()
                    
                    env.DISCOVERY_RUN_ID = readJSON(text: discoveryResp).runId
                    
                    // 3. 上傳 analytics findings
                    def analyticsResp = sh(
                        script: """curl -sk -X POST \
                            'https://${GCM_HOST}${GCM_PV_PATH}/api/v1/upload-qse-findings/analytics?repositoryUrl=${REPO_NAME}' \
                            -H 'Authorization: Bearer ${token}' \
                            -F 'file=@./qse_results/quantum_safe_cryptography_analysis_findings_java.json'""",
                        returnStdout: true
                    ).trim()
                    
                    env.ANALYTICS_RUN_ID = readJSON(text: analyticsResp).runId
                }
            }
        }
        
        stage('Verify Import (Critical!)') {
            steps {
                script {
                    // ⚠️ 不能只看 HTTP 200,要輪詢 run-status 確認真的 import 成功
                    // 之前親身踩過 "Step 1 Upload Completed 但 Step 2 Transformation Failed"
                    
                    [env.DISCOVERY_RUN_ID, env.ANALYTICS_RUN_ID].each { runId ->
                        timeout(time: 5, unit: 'MINUTES') {
                            waitUntil {
                                def statusResp = sh(
                                    script: """curl -sk \
                                        'https://${GCM_HOST}${GCM_PV_PATH}/api/v1/run-status/${runId}' \
                                        -H 'Authorization: Bearer ${env.GCM_TOKEN}'""",
                                    returnStdout: true
                                ).trim()
                                
                                def parsed = readJSON(text: statusResp)
                                
                                if (parsed.status == 'FAILED') {
                                    error("GCM import failed for run ${runId}: ${parsed.message}")
                                }
                                return parsed.status == 'COMPLETED'
                            }
                        }
                    }
                }
            }
        }
    }
    
    post {
        success {
            emailext(
                to: env.NOTIFY_TO,
                subject: "[GCM-Scan] ✅ ${env.REPO_NAME} 掃描完成",
                mimeType: 'text/plain',
                body: """
掃描結果摘要:
─────────────────────
Repository:      ${env.REPO_NAME}
Branch:          ${env.BRANCH_NAME}
Build:           #${env.BUILD_NUMBER}
Discovery run:   ${env.DISCOVERY_RUN_ID}
Analytics run:   ${env.ANALYTICS_RUN_ID}

詳細結果:
${env.JENKINS_URL}job/${env.JOB_NAME}/${env.BUILD_NUMBER}/
                """
            )
        }
        
        failure {
            emailext(
                to: env.NOTIFY_TO,
                subject: "[GCM-Scan] ❌ ${env.REPO_NAME} 掃描失敗",
                mimeType: 'text/plain',
                attachLog: true,  // 附上 Jenkins console log
                body: """
失敗摘要:
─────────────────────
Repository:      ${env.REPO_NAME}
Build:           #${env.BUILD_NUMBER}
失敗階段:        ${env.STAGE_NAME}

排查建議:
  1. 看附件的 Jenkins console log
  2. 連到 GCM 看 data quality report
  3. 確認 QSE CLI 是否有正常產出 JSON

Build URL:
${env.JENKINS_URL}job/${env.JOB_NAME}/${env.BUILD_NUMBER}/console
                """
            )
        }
    }
}
```

### 關鍵設計重點

1. **Verify Import 階段絕對不能省略** — HTTP 200 不等於成功,必須輪詢 `run-status` 直到 `COMPLETED` 或 `FAILED`
2. **Secrets 全部走 Jenkins Credentials Store** — 不要寫死密碼/token
3. **OpenSSH for Windows** — Win10+ 內建,Jenkins 用 SSH 觸發 QSE CLI
4. **`-da` 旗標** — Cryptography analysis 掃描必加,API discovery 掃描不加

---

## 5. PoC 階段執行步驟(分段驗證)

建議分階段做,每段都打通再進下一段,降低 debug 範圍:

### Phase 1:QSE CLI 手動驗證(不接 Jenkins)

**目標**:確認 QSE CLI 在 Windows 上能跑出 GCM 認得的原生 JSON。

```bash
# 在 QSE Windows 主機上,Git Bash 內
cd "/c/Downloads/IBM QSE 2.2.4/IBM_QSE_2.2.4_CLI_EN"
chmod +x *.sh

# 第一次跑會跳 license,接受後繼續
./cli.sh -h

# 對 insecure-bank-master 跑兩種掃描
./cli.sh -i /c/projects/insecure-bank-master/src \
         -l .java \
         -o ./output_discovery

./cli.sh -i /c/projects/insecure-bank-master/src \
         -l .java \
         -cf "/c/projects/insecure-bank-master/target/classes;/c/projects/insecure-bank-master/target/dependency" \
         -da \
         -o ./output_analytics
```

**驗收標準**:`output_*` 資料夾內出現:
- `quantum_safe_api_discovery_findings.json`
- `quantum_safe_cryptography_analysis_findings_java.json`

### Phase 2:GCM 手動上傳驗證

**目標**:把 Phase 1 產生的 JSON 透過 GCM Web UI 上傳,確認 Step 2 Transformation 成功(不是之前那個 Failed)。

操作:
1. 開 GCM Web UI 的 Import profiles 頁面
2. "QSE discovery findings report" 那列 → Upload file → 選 `quantum_safe_api_discovery_findings.json`
3. "QSE analytics findings report" 那列 → Upload file → 選 `quantum_safe_cryptography_analysis_findings_java.json`
4. 觀察 Scan timeline:Step 1 Upload ✅ → Step 2 Transformation ✅ → Step 3 Ingestion ✅

**驗收標準**:三個 step 都綠燈,IT assets / Cryptographic objects / Code assets 欄位有數字。

### Phase 3:GCM REST API 上傳驗證(curl)

**目標**:用 curl 重現 Phase 2 的上傳,並驗證 `run-status` 輪詢邏輯。

```bash
# 1. 拿 token
TOKEN=$(curl -sk -X POST \
    "https://10.107.85.165:31443/auth/realms/gcmrealm/protocol/openid-connect/token" \
    -d "username=gcmadmin" \
    -d "password=xxx" \
    -d "grant_type=password" \
    -d "client_id=gcmclient" \
    -d "client_secret=xxx" \
    | jq -r .access_token)

# 2. 上傳 discovery findings
RUN_ID=$(curl -sk -X POST \
    "https://10.107.85.165:31443/ibm/pv/api/v1/upload-qse-findings/discovery?repositoryUrl=insecure-bank-master" \
    -H "Authorization: Bearer ${TOKEN}" \
    -F "file=@./quantum_safe_api_discovery_findings.json" \
    | jq -r .runId)

echo "Run ID: ${RUN_ID}"

# 3. 輪詢 run-status
while true; do
    STATUS=$(curl -sk \
        "https://10.107.85.165:31443/ibm/pv/api/v1/run-status/${RUN_ID}" \
        -H "Authorization: Bearer ${TOKEN}" \
        | jq -r .status)
    
    echo "Status: ${STATUS}"
    
    [ "$STATUS" = "COMPLETED" ] && break
    [ "$STATUS" = "FAILED" ] && exit 1
    sleep 5
done
```

**驗收標準**:Status 在 30 秒內變成 `COMPLETED`,GCM Web UI 上看到資產增加。

### Phase 4:Jenkins SMTP 通知驗證(獨立 hello-world job)

**目標**:確認 Jenkins SMTP 設定正確,email 能進到收件夾。

建一個最小 job:

```groovy
pipeline {
    agent any
    stages {
        stage('Test') {
            steps {
                echo 'Testing SMTP'
            }
        }
    }
    post {
        always {
            mail to: 'george@your.domain',
                 subject: 'Jenkins SMTP test',
                 body: 'If you see this, SMTP works.'
        }
    }
}
```

**驗收標準**:收到 email,沒進垃圾郵件。

### Phase 5:Phase 1-4 整合到完整 Jenkinsfile

**目標**:把前四個 phase 串成一條 pipeline,跑一次 end-to-end。

驗收標準:
- Jenkins job 完整跑完,綠燈
- 收到成功 email,內容包含 GCM run-id 和連結
- GCM Web UI 上看到對應 commit 的資產

### Phase 6:刻意觸發失敗,驗證失敗通知

**目標**:故意製造失敗(例如關 GCM 服務、傳壞檔),確認失敗通知有發、內容有用。

驗收標準:
- 收到失敗 email
- Email 內含階段名稱、Jenkins console log 附件
- 排查指引清楚指出下一步要做什麼

---

## 6. 設計階段的 MCP 用法(Bob 怎麼幫忙)

PoC 跑通後,以後新增 repo 的設定流程:

```
你對 Bob 說:
"幫我為 backend-service 這個 Java 專案建一個每日 03:00 的 QSE 掃描 job,
 沿用 insecure-bank-master 的範本,通知收件人改成 backend-team@..."

Bob 透過 MCP:
  1. [Git MCP] 看 backend-service repo 結構,確認是 Maven 專案
  2. [Jenkins MCP] 複製 insecure-bank-master 的 job 設定
  3. [Filesystem MCP] 產生新的 Jenkinsfile,改 cron + 通知收件人
  4. [Git MCP] 開 PR 到 backend-service repo
  5. 給你一份摘要,等你 approve

你 review PR、merge → Jenkins 自動偵測新 job → 隔天凌晨自動跑
```

**Bob 在這層做的事都是「設計」,不是「執行」**。實際的掃描和上傳依然是 Jenkins 透過寫死的 REST 跑,不會被 LLM 推理影響。

### 維運階段的 MCP 用法(對話查詢)

```
你:「上週的 QSE 掃描有沒有失敗的?」
Bob → Jenkins MCP 查最近 builds → 整理回答

你:「為什麼 backend-service 那個 build 一直 fail?」
Bob → Jenkins MCP 抓 console log + GCM MCP 查 import status
   → 整理出根因建議

你:「這個 critical 漏洞已經修了,把 GCM 上的 violation 標為 resolved」
Bob → GCM MCP 呼叫 /api/v1/assets/remediation/resolved
```

**這也是 MCP 主場**,但不影響 production pipeline 的可靠性。

---

## 7. 風險與緩解

| 風險 | 影響 | 緩解 |
|------|------|------|
| QSE CLI 版本升級導致 JSON schema 變動 | GCM import transformation 失敗 | 鎖定 CLI 版本(2.2.4),版本升級時手動跑 Phase 1-2 重新驗證 |
| GCM Keycloak token 過期 | 上傳階段 401 | 每次 pipeline 跑都重新取 token,不要長期快取 |
| QSE Windows 主機掛掉 | 整個 pipeline fail | 失敗通知必須包含 SSH 階段的錯誤,讓人類可區分是 QSE 還是 GCM 出問題 |
| 大型 repo 掃描超時 | Jenkins job 卡住 | 每個 stage 設 timeout,超時自動 fail |
| 假成功(HTTP 200 但 transformation 失敗) | 以為有資料但其實沒有 | **必做**:`run-status` 輪詢直到 `COMPLETED` |
| Bob 在 production 流程裡被誤用 | LLM 推理錯誤導致 pipeline 不穩 | Bob 只用於 Layer 1 設計與維運查詢,Layer 2 執行只走 REST |

---

## 8. 參考資料

- **GCM API spec**:`https://10.107.85.165:31443/ibm/swagger-docs`(內網)
- **QSE CLI 文件**:https://www.ibm.com/docs/en/quantum-safe/quantum-safe-explorer/2.x?topic=cli-using-quantum-safe-explorer
- **QSE 2.2.4 CLI 套件位置**:`Downloads/IBM QSE 2.2.4/QSE 2.4.4 Installer/IBM_QSE_2.2.4_CLI_EN/`
- **GCM 內建 import profiles**:
  - QSE discovery findings report (transformation ID: `e26c1f5d-5305-4dc3-840f-d72459307f70`)
  - QSE analytics findings report (transformation ID: `2bec9393-0a9e-4bfe-93b4-572c8b063ffa`)
  - CBOM report

---

## 9. 下一步

選一個 Phase 開始驗證(建議從 Phase 1 開始):

- [ ] **Phase 1**:QSE CLI 手動跑出原生 JSON
- [ ] **Phase 2**:GCM Web UI 手動上傳,確認 Transformation 成功
- [ ] **Phase 3**:curl 重現上傳 + run-status 輪詢
- [ ] **Phase 4**:Jenkins SMTP hello-world
- [ ] **Phase 5**:整合 Jenkinsfile end-to-end
- [ ] **Phase 6**:刻意觸發失敗,驗證失敗通知

每個 Phase 打通後再進下一個,**不要一次寫完整個 pipeline**。
