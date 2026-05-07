# Jenkins MCP Server 插件完整配置說明

根據官方文檔 (https://plugins.jenkins.io/mcp-server/)，以下是 Jenkins MCP Server 插件的完整說明：

## 插件概述

MCP (Model Context Protocol) Server 插件為 Jenkins 實現了模型上下文協議的服務器端組件，使 Jenkins 能夠作為 MCP 服務器，為 MCP 客戶端（如 LLM 驅動的應用程序或 IDE）提供上下文、工具和功能。

**基於 MCP Java SDK 版本**: 0.17.2（實現 MCP 規範版本 2025-06-18）

---

## 安裝要求

- **Jenkins 版本**: 2.533 或更高版本

---

## 配置方法

### 基本配置
插件安裝後會自動設置必要的端點和工具，**無需額外配置**。

### 系統屬性配置

可通過以下系統屬性自定義插件行為：

```bash
# 設置日誌行數上限（默認 10000）
-Dio.jenkins.plugins.mcp.server.extensions.BuildLogsExtension.limit.max=10000

# 禁用無狀態端點（默認 false）
-Dio.jenkins.plugins.mcp.server.Endpoint.disableMcpStateless=true

# 禁用 SSE 端點（默認 false）
-Dio.jenkins.plugins.mcp.server.Endpoint.disableMcpSse=true

# 禁用 Streamable HTTP 端點（默認 false）
-Dio.jenkins.plugins.mcp.server.Endpoint.disableMcpStreamable=true
```

### Origin Header 驗證

```bash
# 啟用 Origin header 驗證
-Dio.jenkins.plugins.mcp.server.Endpoint.requireOriginMatch=true

# 強制要求 Origin header
-Dio.jenkins.plugins.mcp.server.Endpoint.requireOriginHeader=true
```

### Keep-Alive 配置

```bash
# 設置 keep-alive 間隔（默認 30 秒，設為 0 禁用）
-Dio.jenkins.plugins.mcp.server.Endpoint.keepAliveInterval=30
```

---

## 傳輸端點

插件提供三種傳輸端點（默認全部啟用）：

| 傳輸類型 | 端點 | 說明 |
|---------|------|------|
| **Streamable HTTP** | `/mcp-server/mcp` | 帶會話管理的 Streamable HTTP（推薦） |
| **SSE** | `/mcp-server/sse` + `/mcp-server/message` | 帶會話管理的 Server-Sent Events |
| **Stateless** | `/mcp-server/stateless` | 無會話管理的無狀態 HTTP |

**建議**: 使用 Streamable HTTP 以獲得更好的連接可靠性。

---

## 監控端點

### 健康檢查端點
```
<jenkins-url>/mcp-health
```
- 無需身份驗證
- 返回 MCP 服務器狀態和活動連接數
- 健康時返回 HTTP 200，關閉時返回 HTTP 503

### 指標端點
```
<jenkins-url>/mcp-server/metrics
```
- 需要 Jenkins 標準權限
- 提供連接統計信息

---

## 身份驗證設置

### 生成 API Token

1. 登錄 Jenkins
2. 點擊右上角用戶圖標，選擇 **Security**
3. 選擇 **Add new token**
4. 輸入名稱並選擇 **Generate**
5. 複製並安全保存 token（離開頁面後無法再查看）
6. 選擇 **Done** 和 **Save**

### 編碼憑證

**Linux/macOS**:
```bash
echo -n "<username>:<token>" | base64
```

**Windows (PowerShell)**:
```powershell
[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("<username>:<token>"))
```

輸出示例: `dXNlcm5hbWU6dG9rZW4=`

---

## 客戶端配置示例

### Cline
```json
{
  "mcpServers": {
    "jenkins": {
      "type": "streamableHttp",
      "url": "https://jenkins-host/mcp-server/mcp",
      "headers": {
        "Authorization": "Basic <user:token base64>"
      }
    }
  }
}
```

### GitHub Copilot (SSE)
```json
{
  "mcp": {
    "servers": {
      "jenkins": {
        "type": "sse",
        "url": "https://jenkins-host/mcp-server/sse",
        "headers": {
          "Authorization": "Basic <user:token base64>"
        }
      }
    }
  }
}
```

### Claude CLI
```bash
claude mcp add jenkins http://jenkins-host/mcp-server/mcp \
  --transport http \
  --header "Authorization: Basic <user:token base64>"
```

### Windsurf
```json
{
  "servers": {
    "jenkins": {
      "command": "npx",
      "args": [
        "mcp-remote",
        "http://jenkins-host/mcp-server/mcp",
        "--header",
        "Authorization: Bearer ${AUTH_TOKEN}"
      ],
      "env": {
        "AUTH_TOKEN": "Basic <user:token base64>"
      }
    }
  }
}
```

---

## 生產環境部署

### Jenkins/Jetty 配置
```bash
# 增加 HTTP keep-alive 超時時間
--httpKeepAliveTimeout=600000
```

**Docker 部署**:
```yaml
services:
  jenkins:
    image: jenkins/jenkins:lts
    command: ["--httpKeepAliveTimeout=600000"]
```

### Nginx 反向代理配置
```nginx
location ~ ^/(mcp-server|mcp-health)/ {
    proxy_pass http://jenkins;
    proxy_http_version 1.1;
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_set_header Connection "";
    proxy_read_timeout 600s;
    proxy_send_timeout 600s;
}
```

---

## 可用工具

### 任務管理
- **getJob**: 獲取 Jenkins 任務
- **getJobs**: 獲取分頁任務列表
- **triggerBuild**: 觸發構建（支持參數化構建）
- **getQueueItem**: 獲取隊列項信息

### 構建信息
- **getBuild**: 獲取特定構建信息
- **updateBuild**: 更新構建顯示名稱和描述
- **getBuildLog**: 獲取構建日誌（支持分頁）
- **searchBuildLog**: 搜索日誌內容
- **rebuildBuild**: 重新運行構建
- **getReplayScripts**: 獲取 Pipeline 腳本
- **replayBuild**: 使用修改後的腳本重放構建
- **getTestResults**: 獲取測試結果

### SCM 集成
- **getJobScm**: 獲取任務 SCM 配置
- **getBuildScm**: 獲取構建 SCM 配置
- **getBuildChangeSets**: 獲取變更集
- **findJobsWithScmUrl**: 查找使用特定 SCM URL 的任務

### 管理信息
- **whoAmI**: 獲取當前用戶信息
- **getStatus**: 檢查 Jenkins 實例健康狀態

---

## 參數化構建示例

```json
{
  "jobFullName": "my-job",
  "parameters": {
    "BRANCH": "main",
    "DEBUG_MODE": true,
    "ENVIRONMENT": "production",
    "FEATURES": ["feature1", "feature2"],
    "NOTES": "Build triggered via MCP"
  }
}
```

**支持的參數類型**:
- String、Boolean、Choice、Text、Password、Run
- 插件參數（自動檢測）
- 多選參數（數組或列表）

---

## 擴展開發

創建自定義 MCP 工具：

```java
@Extension
public class MyCustomMcpExtension implements McpServerExtension {
    @Tool(description = "My custom tool")
    public String myCustomTool(
        @ToolParam(description = "Input parameter") String input) {
        // 工具實現
    }
}
```

---

## 故障排除

### 常見問題

#### 1. HTTP 503 錯誤 - MCP message handling timed out

**可能原因**:
- Keep-alive 超時設置過短
- 反向代理配置不當
- Jenkins 系統負載過高

**解決方案**:
1. 增加 Jenkins keep-alive 超時時間：
   ```bash
   --httpKeepAliveTimeout=600000
   ```

2. 檢查反向代理配置（如 Nginx）：
   ```nginx
   proxy_read_timeout 600s;
   proxy_send_timeout 600s;
   ```

3. 檢查 Jenkins 系統資源使用情況

#### 2. 連接失敗

**檢查清單**:
- [ ] Jenkins 是否正在運行
- [ ] MCP Server 插件是否已安裝並啟用
- [ ] 端點 URL 是否正確
- [ ] 身份驗證憑證是否有效
- [ ] 防火牆/網路設置是否允許連接

#### 3. 身份驗證失敗

**解決方案**:
1. 確認 API Token 是否有效
2. 檢查 Base64 編碼是否正確
3. 確認用戶權限是否足夠

---

## 許可證

MIT License

## 維護者
- Olivier Lamy
- Yi Gong

## 相關資源
- [MCP 介紹](https://modelcontextprotocol.io)
- [MCP Java SDK](https://github.com/modelcontextprotocol/java-sdk)
- [GitHub 倉庫](https://github.com/jenkinsci/mcp-server-plugin)
- [官方文檔](https://plugins.jenkins.io/mcp-server/)
