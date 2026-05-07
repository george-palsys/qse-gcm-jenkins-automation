# QSE → GCM 自動化掃描 Pipeline

> **目的**: 透過 Jenkins 自動化執行 IBM Quantum Safe Explorer (QSE) 程式碼掃描,並將結果匯入 IBM Guardium Cryptography Manager (GCM)

## 📋 專案概述

此專案實現了一個完整的 DevSecOps 自動化流程:

```
┌──────────────┐    ┌──────────────┐    ┌──────────────┐
│  Jenkins     │───▶│  QSE CLI     │───▶│  GCM API     │
│  (排程觸發)  │    │  (掃描程式碼)│    │  (儲存資產)  │
└──────────────┘    └──────────────┘    └──────────────┘
       │                                        │
       └────────────────┬───────────────────────┘
                        ▼
                  ┌──────────────┐
                  │  SMTP 通知   │
                  │  (結果報告)  │
                  └──────────────┘
```

## 🏗️ 架構設計

### 兩層架構原則

**Layer 1: 設計階段 (MCP 主場)**
- 使用 Bob Shell + MCP 進行對話式設計
- 產生 Jenkinsfile、配置文件、腳本
- 人類 review 後部署

**Layer 2: 執行階段 (REST 主場)**
- Jenkins 透過寫死的 REST API 執行
- 確保可重現性和穩定性
- 不依賴 LLM 推理

### 元件職責

| 元件 | 職責 | 技術 |
|------|------|------|
| **Jenkins** | 排程觸發、流程協調 | Groovy Pipeline |
| **QSE CLI** | 程式碼掃描、產生 JSON | SSH 遠端執行 |
| **GCM** | 接收 findings、資產管理 | REST API |
| **SMTP** | 結果通知 | Jenkins Email Extension |
| **Bob Shell** | 設計輔助、維運查詢 | MCP (僅設計階段) |

## 📁 專案結構

```
qse-gcm-jenkins-automation/
├── README.md                          # 本文件
├── Jenkinsfile                        # 完整 pipeline 定義
├── .gitignore                         # Git 忽略規則
├── config/
│   ├── config.example.json           # 配置範例
│   └── smtp-settings.json            # SMTP 設定範例
├── scripts/
│   ├── qse-scan.sh                   # QSE 掃描腳本
│   ├── gcm-upload.sh                 # GCM 上傳腳本
│   └── verify-import.sh              # 驗證 import 狀態
├── phases/
│   ├── phase1-qse-manual.md          # Phase 1: QSE CLI 手動驗證
│   ├── phase2-gcm-webui.md           # Phase 2: GCM Web UI 上傳
│   ├── phase3-curl-api.sh            # Phase 3: curl REST API 驗證
│   ├── phase4-smtp-test.groovy       # Phase 4: Jenkins SMTP 測試
│   ├── phase5-integration.md         # Phase 5: 完整整合
│   └── phase6-failure-test.md        # Phase 6: 失敗場景測試
├── docs/
│   ├── qse-gcm-pipeline-plan.md      # 完整規劃文檔
│   ├── gcm-api-reference.md          # GCM API 參考
│   └── troubleshooting.md            # 故障排除指南
└── examples/
    ├── sample-discovery-findings.json # 範例 discovery JSON
    └── sample-analytics-findings.json # 範例 analytics JSON
```

## 🚀 快速開始

### 前置需求

1. **Jenkins 環境**
   - Jenkins 2.x 以上
   - Email Extension Plugin
   - Pipeline Plugin

2. **QSE Windows 主機**
   - IBM QSE 2.2.4 CLI
   - OpenSSH Server (Win10+ 內建)
   - Git Bash

3. **GCM 環境**
   - GCM 2.0.0 以上
   - Keycloak 認證已設定
   - Import profiles 已啟用

4. **Jenkins Credentials**
   ```
   - qse-ssh-user: QSE Windows 主機 SSH 憑證
   - gcm-keycloak: GCM Keycloak 使用者名稱/密碼
   - gcm-client-secret: GCM client secret
   ```

### 分階段驗證 (建議順序)

#### Phase 1: QSE CLI 手動驗證
```bash
# 在 QSE Windows 主機上執行
cd "/c/Downloads/IBM QSE 2.2.4/IBM_QSE_2.2.4_CLI_EN"
./cli.sh -i /c/projects/your-repo/src -l .java -o ./output_discovery
```
**目標**: 確認 QSE CLI 能產生 GCM 認得的 JSON

#### Phase 2: GCM Web UI 上傳
1. 開啟 GCM Web UI
2. 進入 Import profiles 頁面
3. 上傳 Phase 1 產生的 JSON
4. 確認 Transformation 成功

**目標**: 驗證 JSON 格式正確

#### Phase 3: curl REST API 驗證
```bash
# 執行 phases/phase3-curl-api.sh
./phases/phase3-curl-api.sh
```
**目標**: 驗證 REST API 上傳和 run-status 輪詢

#### Phase 4: Jenkins SMTP 測試
```groovy
// 在 Jenkins 建立測試 job
// 使用 phases/phase4-smtp-test.groovy
```
**目標**: 確認 SMTP 通知正常

#### Phase 5: 完整整合
```bash
# 部署 Jenkinsfile 到 Jenkins
# 執行完整 pipeline
```
**目標**: End-to-end 流程驗證

#### Phase 6: 失敗場景測試
- 故意製造失敗
- 驗證失敗通知內容
- 確認排查指引有用

**目標**: 驗證錯誤處理機制

## 🔧 配置說明

### Jenkins Pipeline 參數

```groovy
parameters {
    string(name: 'TARGET_REPO', defaultValue: '', description: 'Git repo URL')
    string(name: 'BRANCH', defaultValue: 'main', description: 'Branch to scan')
    string(name: 'NOTIFY_TO', defaultValue: 'team@example.com', description: 'Email recipients')
}
```

### 環境變數

```groovy
environment {
    QSE_HOST     = 'qse-windows.your.domain'
    GCM_HOST     = '10.107.85.165:31443'
    GCM_PV_PATH  = '/ibm/pv'
}
```

## 📧 通知設計

### 成功通知
```
Subject: [GCM-Scan] ✅ {repo-name} 掃描完成

掃描結果摘要:
─────────────────────
Repository:      insecure-bank-master
Branch:          main
Discovery run:   abc-123
Analytics run:   def-456

詳細結果: [GCM URL]
```

### 失敗通知
```
Subject: [GCM-Scan] ❌ {repo-name} 掃描失敗

失敗階段:        GCM Import
錯誤訊息:        Transformation failed

排查建議:
  1. 檢查 Jenkins console log (已附件)
  2. 查看 GCM data quality report
  3. 確認 QSE CLI 輸出格式
```

## 🔍 關鍵設計重點

### 1. Verify Import 階段不可省略
```groovy
// ⚠️ HTTP 200 不等於成功
// 必須輪詢 run-status 直到 COMPLETED
waitUntil {
    def status = getRunStatus(runId)
    if (status == 'FAILED') {
        error("Import failed")
    }
    return status == 'COMPLETED'
}
```

### 2. Secrets 管理
- 所有密碼/token 存在 Jenkins Credentials Store
- 不要寫死在程式碼中
- 使用 `credentials()` 函數注入

### 3. QSE CLI 旗標
- API discovery: 不加 `-da`
- Cryptography analysis: **必須**加 `-da`

### 4. 錯誤處理
- 每個 stage 設定 timeout
- 失敗時附上 console log
- 提供明確的排查步驟

## 🛠️ Bob Shell 使用方式

### 設計階段 (推薦)
```
你: "幫我為 backend-service 建立 QSE 掃描 job"

Bob 透過 MCP:
  1. 查看 repo 結構
  2. 複製範本 Jenkinsfile
  3. 調整配置
  4. 開 PR 等待 review
```

### 維運階段 (推薦)
```
你: "上週的掃描有失敗嗎?"
Bob: 查詢 Jenkins builds → 整理結果

你: "為什麼 backend-service 一直 fail?"
Bob: 分析 console log + GCM status → 提供建議
```

### 執行階段 (不推薦)
❌ 不要讓 Bob 直接執行 production pipeline
✅ 讓 Jenkins 透過寫死的 REST 執行

## ⚠️ 風險與緩解

| 風險 | 緩解措施 |
|------|----------|
| QSE CLI 版本升級導致 schema 變動 | 鎖定版本 2.2.4,升級前重新驗證 |
| GCM token 過期 | 每次 pipeline 重新取 token |
| QSE 主機掛掉 | 失敗通知包含 SSH 錯誤資訊 |
| 大型 repo 掃描超時 | 每個 stage 設定 timeout |
| 假成功 (HTTP 200 但 transformation 失敗) | **必做**: run-status 輪詢 |

## 📚 參考資料

- [GCM API Swagger](https://10.107.85.165:31443/ibm/swagger-docs)
- [QSE CLI 文件](https://www.ibm.com/docs/en/quantum-safe/quantum-safe-explorer/2.x)
- [完整規劃文檔](docs/qse-gcm-pipeline-plan.md)
- [GCM API 參考](docs/gcm-api-reference.md)
- [故障排除指南](docs/troubleshooting.md)

## 🤝 貢獻指南

1. 每個 Phase 都要驗證通過才進下一個
2. 不要一次寫完整個 pipeline
3. 失敗時記錄錯誤訊息和解決方法
4. 更新文檔反映實際情況

## 📝 版本歷史

- **v1.0.0** (2026-05-06): 初始版本
  - 完整 6 階段驗證流程
  - SMTP 通知機制
  - Bob Shell MCP 整合設計

## 📄 授權

內部專案,僅供公司內部使用。

## 👥 聯絡方式

- 專案負責人: George
- Email: george@your.domain
- 技術支援: security-team@your.domain
