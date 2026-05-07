# Bob Shell MCP Server 完整配置指南

## 📋 目錄
1. [配置檔位置](#配置檔位置)
2. [完整配置範例](#完整配置範例)
3. [GCM MCP Server 配置說明](#gcm-mcp-server-配置說明)
4. [Jenkins MCP Server 配置說明](#jenkins-mcp-server-配置說明)
5. [Jenkins API Token 產生步驟](#jenkins-api-token-產生步驟)
6. [配置驗證方法](#配置驗證方法)
7. [安全注意事項](#安全注意事項)
8. [團隊使用模板](#團隊使用模板)
9. [常見問題排除](#常見問題排除)

---

## 配置檔位置

Bob Shell 的 MCP 配置檔位於專案根目錄下：

```
<專案根目錄>/.bob/settings.json
```

**範例路徑**：
- Windows: `C:\workspacce\.bob\settings.json`
- Linux/Mac: `/path/to/project/.bob/settings.json`

---

## 完整配置範例

### 當前正確配置（已修復）

```json
{
    "mcpServers": {
        "gcm": {
            "command": "python",
            "args": [
                "-m",
                "src.server",
                "--transport",
                "stdio"
            ],
            "cwd": "C:/workspacce/ibm-gcm-mcp-server",
            "env": {
                "GCM_HOST": "10.107.85.165",
                "GCM_API_PORT": "31443",
                "GCM_KEYCLOAK_PORT": "30443",
                "GCM_USERNAME": "gcmadmin",
                "GCM_PASSWORD": "P@ssw0rd",
                "GCM_CLIENT_ID": "gcmclient",
                "GCM_CLIENT_SECRET": "962f939415245f5c8ddd06d76060698e",
                "GCM_VERIFY_SSL": "false",
                "GCM_AUTH_MODE": "auto"
            },
            "timeout": 30000,
            "trust": false
        },
        "jenkins": {
            "transport": "streamableHttp",
            "url": "http://10.107.85.173:8080/mcp-server/mcp",
            "headers": {
                "Authorization": "Basic YWRtaW46MTExNWM1ZmVlMzYzMTZkMjMwZTUxMmIzZjdiZjM5ZTY3OQ=="
            },
            "timeout": 120000,
            "trust": false
        }
    }
}
```

---

## GCM MCP Server 配置說明

### 配置類型：`stdio` (本地進程)

GCM MCP Server 使用 **stdio 傳輸模式**，Bob Shell 會在本地啟動 Python 進程。

### 欄位說明

| 欄位 | 類型 | 說明 | 範例值 |
|------|------|------|--------|
| `command` | string | 執行命令 | `"python"` |
| `args` | array | 命令參數 | `["-m", "src.server", "--transport", "stdio"]` |
| `cwd` | string | 工作目錄（絕對路徑） | `"C:/workspacce/ibm-gcm-mcp-server"` |
| `env` | object | 環境變數 | 見下方詳細說明 |
| `timeout` | number | 超時時間（毫秒） | `30000` (30秒) |
| `trust` | boolean | 是否信任此 server | `false` |

### 環境變數說明

| 環境變數 | 必填 | 說明 | 範例值 |
|----------|------|------|--------|
| `GCM_HOST` | ✅ | GCM 主機 IP 或域名 | `"10.107.85.165"` |
| `GCM_API_PORT` | ✅ | GCM API 端口 | `"31443"` |
| `GCM_KEYCLOAK_PORT` | ✅ | Keycloak 認證端口 | `"30443"` |
| `GCM_USERNAME` | ✅ | GCM 管理員帳號 | `"gcmadmin"` |
| `GCM_PASSWORD` | ✅ | GCM 管理員密碼 | `"P@ssw0rd"` |
| `GCM_CLIENT_ID` | ✅ | Keycloak Client ID | `"gcmclient"` |
| `GCM_CLIENT_SECRET` | ✅ | Keycloak Client Secret | `"962f939415245f5c8ddd06d76060698e"` |
| `GCM_VERIFY_SSL` | ❌ | 是否驗證 SSL 憑證 | `"false"` (開發環境) |
| `GCM_AUTH_MODE` | ❌ | 認證模式 | `"auto"` (自動重新認證) |

### 前置需求

1. **Python 環境**：需要 Python 3.8+ 且已安裝相關套件
2. **GCM MCP Server 原始碼**：位於 `cwd` 指定的目錄
3. **網路連通性**：能夠連接到 GCM 主機的 API 和 Keycloak 端口

---

## Jenkins MCP Server 配置說明

### 配置類型：`streamableHttp` (HTTP 傳輸)

Jenkins MCP Server 使用 **Streamable HTTP 傳輸模式**（官方推薦），透過 HTTP 協議與 Jenkins 通訊。

### 欄位說明

| 欄位 | 類型 | 說明 | 範例值 |
|------|------|------|--------|
| `transport` | string | 傳輸模式 | `"streamableHttp"` |
| `url` | string | Jenkins MCP 端點 URL | `"http://10.107.85.173:8080/mcp-server/mcp"` |
| `headers` | object | HTTP 請求標頭 | 包含 Authorization |
| `timeout` | number | 超時時間（毫秒） | `120000` (120秒) |
| `trust` | boolean | 是否信任此 server | `false` |

### 傳輸模式選擇

Bob Shell 支援三種 MCP 傳輸模式：

| 模式 | 適用場景 | 優點 | 缺點 |
|------|----------|------|------|
| `stdio` | 本地進程 | 簡單、快速 | 僅限本機 |
| `streamableHttp` | 遠端 HTTP 服務 | **穩定、推薦** | 需要網路 |
| `sse` | Server-Sent Events | 即時推送 | 連接不穩定 |

**Jenkins 推薦使用 `streamableHttp`**，因為：
- 連接更穩定
- 錯誤處理更完善
- 官方文檔推薦

### URL 端點說明

Jenkins MCP Server 插件暴露的固定端點：

```
http://<JENKINS_HOST>:<PORT>/mcp-server/mcp
```

**組成部分**：
- `<JENKINS_HOST>`: Jenkins 伺服器 IP 或域名
- `<PORT>`: Jenkins HTTP 端口（預設 8080）
- `/mcp-server/mcp`: 固定路徑（由 Jenkins MCP Server 插件提供）

**範例**：
- 內網直連: `http://10.107.85.173:8080/mcp-server/mcp`
- 反向代理: `https://jenkins.company.com/mcp-server/mcp`

### Authorization Header 說明

Jenkins 使用 **HTTP Basic Authentication**，格式為：

```
Authorization: Basic <BASE64_ENCODED_CREDENTIALS>
```

**BASE64 編碼內容**：`username:api_token`

**當前配置解碼**：
```
YWRtaW46MTExNWM1ZmVlMzYzMTZkMjMwZTUxMmIzZjdiZjM5ZTY3OQ==
↓ Base64 解碼
admin:1115c5fee36316d230e512b3f7bf39e679
```

⚠️ **重要**：這個 base64 字串等同於明文密碼，必須妥善保管！

### 前置需求

1. **Jenkins MCP Server 插件**：
   - 進入 Jenkins → Manage Jenkins → Plugins
   - 搜尋並安裝 `MCP Server` 插件
   - 重啟 Jenkins

2. **API Token**：
   - 需要有效的 Jenkins API Token（見下方產生步驟）

3. **網路連通性**：
   - 能夠連接到 Jenkins 伺服器的 HTTP 端口

---

## Jenkins API Token 產生步驟

### 步驟 1：登入 Jenkins

訪問 Jenkins Web UI：`http://10.107.85.173:8080`

### 步驟 2：進入個人設定

1. 點擊右上角的使用者名稱（例如：`admin`）
2. 選擇 **Configure** 或 **設定**

### 步驟 3：產生 API Token

1. 找到 **API Token** 區塊
2. 點擊 **Add new Token** 或 **新增 Token**
3. 輸入 Token 名稱（例如：`bob-shell-mcp`）
4. 點擊 **Generate** 或 **產生**
5. **立即複製顯示的 Token**（只會顯示一次！）

**範例 Token**：
```
1115c5fee36316d230e512b3f7bf39e679
```

### 步驟 4：產生 Base64 編碼

將 `username:token` 進行 Base64 編碼：

#### Windows PowerShell

```powershell
$username = "admin"
$token = "1115c5fee36316d230e512b3f7bf39e679"
$credentials = "${username}:${token}"
$bytes = [System.Text.Encoding]::ASCII.GetBytes($credentials)
$base64 = [System.Convert]::ToBase64String($bytes)
Write-Host "Authorization: Basic $base64"
```

#### Linux/Mac Bash

```bash
echo -n "admin:1115c5fee36316d230e512b3f7bf39e679" | base64
```

#### 線上工具

訪問 https://www.base64encode.org/
- 輸入：`admin:1115c5fee36316d230e512b3f7bf39e679`
- 點擊 Encode
- 複製結果

### 步驟 5：更新配置檔

將產生的 Base64 字串填入 `settings.json`：

```json
{
    "mcpServers": {
        "jenkins": {
            "transport": "streamableHttp",
            "url": "http://10.107.85.173:8080/mcp-server/mcp",
            "headers": {
                "Authorization": "Basic <你產生的Base64字串>"
            },
            "timeout": 120000,
            "trust": false
        }
    }
}
```

---

## 配置驗證方法

### 方法 1：使用 Bob Shell 內建指令

重啟 Bob Shell 後，執行：

```
/mcp
```

**預期輸出**：
```
✅ gcm: connected (15 tools)
✅ jenkins: connected (12 tools)
```

### 方法 2：檢查健康端點

#### GCM 健康檢查

```powershell
# 測試 GCM API 連通性
Invoke-WebRequest -Uri "https://10.107.85.165:31443/api/v1/health" -SkipCertificateCheck
```

#### Jenkins 健康檢查

```powershell
# 測試 Jenkins MCP 端點（無需認證）
Invoke-WebRequest -Uri "http://10.107.85.173:8080/mcp-health"
```

**預期回應**：HTTP 200 + JSON 包含活動連接數

### 方法 3：測試 Jenkins 認證

```powershell
$headers = @{
    "Authorization" = "Basic YWRtaW46MTExNWM1ZmVlMzYzMTZkMjMwZTUxMmIzZjdiZjM5ZTY3OQ=="
}
Invoke-WebRequest -Uri "http://10.107.85.173:8080/mcp-server/mcp" -Headers $headers -Method GET
```

**預期回應**：HTTP 200（不是 401 Unauthorized）

### 方法 4：查看錯誤日誌

```powershell
Get-Content "C:\workspacce\.bob\.bob-errors\errors-$(Get-Date -Format 'yyyy-MM-dd').log" -Tail 50
```

---

## 安全注意事項

### 🔒 敏感資訊保護

**settings.json 包含以下敏感資訊**：

1. **GCM 憑證**：
   - `GCM_USERNAME` / `GCM_PASSWORD`
   - `GCM_CLIENT_SECRET`

2. **Jenkins API Token**：
   - `Authorization` header 的 Base64 字串（等同明文 Token）

### ⚠️ 必須遵守的安全規則

| ❌ 禁止行為 | ✅ 正確做法 |
|------------|-----------|
| 將 settings.json commit 到 Git | 加入 `.gitignore` |
| 在 Slack/Teams 貼配置內容 | 只分享模板（無 secret） |
| 截圖包含完整配置 | 遮蔽敏感欄位 |
| 共用同一個 API Token | 每人產生自己的 Token |
| 將配置檔放在共享資料夾 | 放在個人目錄 |

### 🛡️ 建議的安全措施

1. **使用環境變數**（進階）：
   ```json
   {
       "mcpServers": {
           "gcm": {
               "env": {
                   "GCM_PASSWORD": "${GCM_PASSWORD_FROM_ENV}"
               }
           }
       }
   }
   ```

2. **定期輪換 Token**：
   - 每 90 天更換一次 Jenkins API Token
   - 在 Jenkins 介面可隨時 Revoke 舊 Token

3. **最小權限原則**：
   - Jenkins Token 只給必要的權限
   - GCM 帳號使用專用的服務帳號（非個人帳號）

4. **監控異常存取**：
   - 定期檢查 Jenkins 的 API Token 使用記錄
   - 監控 GCM 的登入日誌

### 🚨 洩漏應變措施

**如果 settings.json 不慎洩漏**：

1. **立即 Revoke Jenkins API Token**：
   - Jenkins → 個人設定 → API Token → Revoke

2. **更改 GCM 密碼**：
   - 登入 GCM → 使用者管理 → 更改密碼

3. **檢查異常活動**：
   - 查看 Jenkins 建置歷史
   - 檢查 GCM 審計日誌

4. **更新所有配置**：
   - 產生新的 Token
   - 更新 settings.json
   - 通知團隊成員

---

## 團隊使用模板

### 給團隊成員的安全模板

**檔案名稱**：`bob-shell-mcp-template.json`

```json
{
    "mcpServers": {
        "gcm": {
            "command": "python",
            "args": [
                "-m",
                "src.server",
                "--transport",
                "stdio"
            ],
            "cwd": "<請填入 ibm-gcm-mcp-server 的絕對路徑>",
            "env": {
                "GCM_HOST": "10.107.85.165",
                "GCM_API_PORT": "31443",
                "GCM_KEYCLOAK_PORT": "30443",
                "GCM_USERNAME": "<請填入你的 GCM 帳號>",
                "GCM_PASSWORD": "<請填入你的 GCM 密碼>",
                "GCM_CLIENT_ID": "gcmclient",
                "GCM_CLIENT_SECRET": "<請向管理員索取>",
                "GCM_VERIFY_SSL": "false",
                "GCM_AUTH_MODE": "auto"
            },
            "timeout": 30000,
            "trust": false
        },
        "jenkins": {
            "transport": "streamableHttp",
            "url": "http://10.107.85.173:8080/mcp-server/mcp",
            "headers": {
                "Authorization": "Basic <請填入你產生的 Base64 編碼>"
            },
            "timeout": 120000,
            "trust": false
        }
    }
}
```

### 設定步驟（給新成員）

1. **複製模板**：
   ```powershell
   Copy-Item "bob-shell-mcp-template.json" "$env:USERPROFILE\.bob\settings.json"
   ```

2. **填入 GCM 憑證**：
   - 向管理員索取 `GCM_CLIENT_SECRET`
   - 填入你的 GCM 帳號密碼

3. **產生 Jenkins API Token**：
   - 參考上方「Jenkins API Token 產生步驟」
   - 產生 Base64 編碼並填入

4. **驗證配置**：
   - 啟動 Bob Shell
   - 執行 `/mcp` 確認連接狀態

---

## 常見問題排除

### Q1: SSE error: Non-200 status code (400)

**原因**：Jenkins 配置使用了錯誤的 `type` 欄位

**解決方案**：
```json
// ❌ 錯誤
"jenkins": {
    "type": "http",
    ...
}

// ✅ 正確
"jenkins": {
    "transport": "streamableHttp",
    ...
}
```

### Q2: HTTP 401 Unauthorized

**原因**：Jenkins API Token 無效或 Base64 編碼錯誤

**檢查步驟**：
1. 解碼 Base64 確認格式正確：
   ```powershell
   [System.Text.Encoding]::ASCII.GetString([System.Convert]::FromBase64String("你的Base64字串"))
   ```
   應該輸出：`username:token`

2. 在 Jenkins 確認 Token 未被 Revoke

3. 重新產生 Token 並更新配置

### Q3: Connection failed for 'gcm': Request timed out

**原因**：GCM MCP Server 啟動失敗或網路不通

**檢查步驟**：
1. 確認 Python 環境：
   ```powershell
   python --version
   python -m src.server --help
   ```

2. 測試 GCM 連通性：
   ```powershell
   Test-NetConnection -ComputerName 10.107.85.165 -Port 31443
   ```

3. 檢查 GCM 憑證是否正確

### Q4: Token verification failed: 'exp' claim expired

**原因**：Bob Shell 的認證 Token 過期（與 Jenkins/GCM 無關）

**解決方案**：
- 重新登入 Bob Shell
- 或等待自動重新認證

### Q5: 修改 settings.json 後沒有生效

**原因**：Bob Shell 需要重啟才能載入新配置

**解決方案**：
1. 完全關閉 Bob Shell
2. 重新啟動
3. 執行 `/mcp` 確認新配置

---

## 附錄：完整欄位參考

### Bob Shell MCP Server 通用欄位

| 欄位 | 類型 | 必填 | 說明 |
|------|------|------|------|
| `command` | string | stdio 模式必填 | 執行的命令 |
| `args` | array | ❌ | 命令參數 |
| `cwd` | string | ❌ | 工作目錄 |
| `env` | object | ❌ | 環境變數 |
| `transport` | string | HTTP 模式必填 | 傳輸模式 |
| `url` | string | HTTP 模式必填 | 端點 URL |
| `headers` | object | ❌ | HTTP 標頭 |
| `timeout` | number | ❌ | 超時時間（毫秒） |
| `trust` | boolean | ❌ | 是否信任 |

### 傳輸模式對照表

| 模式 | 必填欄位 | 選填欄位 |
|------|----------|----------|
| `stdio` | `command` | `args`, `cwd`, `env` |
| `streamableHttp` | `url` | `headers`, `timeout` |
| `sse` | `url` | `headers`, `timeout` |

---

## 版本資訊

- **文件版本**：1.0.0
- **最後更新**：2026-05-07
- **適用 Bob Shell 版本**：1.0.3+
- **維護者**：DevOps Team

---

## 相關文件

- [Jenkins MCP Server 官方文檔](https://plugins.jenkins.io/mcp-server/)
- [MCP 協議規範](https://modelcontextprotocol.io)
- [Bob Shell 使用手冊](../README.md)
- [Jenkins MCP 故障排除](./jenkins-mcp-troubleshooting.md)
