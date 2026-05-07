# Jenkins MCP Server 連接問題診斷與修復

## 當前問題

**錯誤訊息**: HTTP 503 - MCP message handling timed out  
**端點**: `/mcp-server/message`  
**當前配置**: SSE 傳輸模式

---

## 當前配置分析

### Bob Shell 配置 (`.bob/settings.json`)
```json
{
  "jenkins": {
    "transport": "sse",
    "url": "http://10.107.85.173:8080/mcp-server/sse",
    "headers": {
      "Authorization": "Basic YWRtaW46MTExNWM1ZmVlMzYzMTZkMjMwZTUxMmIzZjdiZjM5ZTY3OQ=="
    },
    "timeout": 60000,
    "trust": false
  }
}
```

### 問題分析

1. **SSE 傳輸需要兩個端點**:
   - `/mcp-server/sse` - 建立 SSE 連接
   - `/mcp-server/message` - 發送消息（這個端點超時了）

2. **可能原因**:
   - Jenkins keep-alive 超時設置過短（默認可能不足）
   - SSE 連接不穩定
   - Jenkins 系統負載過高

---

## 解決方案

### 方案 1: 切換到 Streamable HTTP（推薦）

根據官方文檔，Streamable HTTP 是推薦的傳輸方式，提供更好的連接可靠性。

**修改 `.bob/settings.json`**:
```json
{
  "mcpServers": {
    "jenkins": {
      "transport": "streamableHttp",
      "url": "http://10.107.85.173:8080/mcp-server/mcp",
      "headers": {
        "Authorization": "Basic YWRtaW46MTExNWM1ZmVlMzYzMTZkMjMwZTUxMmIzZjdiZjM5ZTY3OQ=="
      },
      "timeout": 60000,
      "trust": false
    }
  }
}
```

**變更說明**:
- `transport`: `"sse"` → `"streamableHttp"`
- `url`: `/mcp-server/sse` → `/mcp-server/mcp`

---

### 方案 2: 調整 Jenkins Keep-Alive 設置

如果繼續使用 SSE，需要增加 Jenkins 的 keep-alive 超時時間。

#### Windows 環境

**修改 Jenkins 啟動參數**:

1. 找到 Jenkins 安裝目錄下的 `jenkins.xml`
2. 在 `<arguments>` 標籤中添加：
   ```xml
   <arguments>
     -Xrs -Xmx256m -Dhudson.lifecycle=hudson.lifecycle.WindowsServiceLifecycle
     -jar "%BASE%\jenkins.war" --httpPort=8080 
     --httpKeepAliveTimeout=600000
   </arguments>
   ```

3. 重啟 Jenkins 服務：
   ```powershell
   Restart-Service Jenkins
   ```

#### Docker 環境

**修改 docker-compose.yml**:
```yaml
services:
  jenkins:
    image: jenkins/jenkins:lts
    command: ["--httpKeepAliveTimeout=600000"]
    ports:
      - "8080:8080"
      - "50000:50000"
```

重啟容器：
```bash
docker-compose restart jenkins
```

---

### 方案 3: 增加系統屬性配置

在 Jenkins 系統屬性中添加 MCP 相關配置。

**設置方式**:

1. 進入 Jenkins → Manage Jenkins → System Properties
2. 添加以下屬性：

```properties
# 增加日誌行數上限
io.jenkins.plugins.mcp.server.extensions.BuildLogsExtension.limit.max=20000

# 調整 keep-alive 間隔（秒）
io.jenkins.plugins.mcp.server.Endpoint.keepAliveInterval=60
```

或在啟動參數中添加：
```bash
-Dio.jenkins.plugins.mcp.server.Endpoint.keepAliveInterval=60
```

---

## 驗證步驟

### 1. 檢查 Jenkins MCP 健康狀態

訪問健康檢查端點（無需認證）：
```
http://10.107.85.173:8080/mcp-health
```

**預期回應**:
- HTTP 200 - 服務正常
- 返回 JSON 包含活動連接數

### 2. 檢查 MCP 指標

訪問指標端點（需要認證）：
```
http://10.107.85.173:8080/mcp-server/metrics
```

### 3. 測試連接

使用 PowerShell 測試端點：

**測試 Streamable HTTP**:
```powershell
$headers = @{
    "Authorization" = "Basic YWRtaW46MTExNWM1ZmVlMzYzMTZkMjMwZTUxMmIzZjdiZjM5ZTY3OQ=="
}
Invoke-WebRequest -Uri "http://10.107.85.173:8080/mcp-server/mcp" -Headers $headers -Method GET
```

**測試 SSE**:
```powershell
$headers = @{
    "Authorization" = "Basic YWRtaW46MTExNWM1ZmVlMzYzMTZkMjMwZTUxMmIzZjdiZjM5ZTY3OQ=="
}
Invoke-WebRequest -Uri "http://10.107.85.173:8080/mcp-server/sse" -Headers $headers -Method GET
```

---

## 檢查清單

在修改配置前，請確認：

- [ ] Jenkins 版本 >= 2.533
- [ ] MCP Server 插件已安裝並啟用
- [ ] API Token 有效且權限足夠
- [ ] 網路連接正常（可以訪問 Jenkins Web UI）
- [ ] 防火牆允許連接到 Jenkins 端口

---

## 推薦配置（最終版本）

```json
{
  "mcpServers": {
    "gcm": {
      "command": "python",
      "args": ["-m", "src.server", "--transport", "stdio"],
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

**變更說明**:
1. Jenkins 傳輸改為 `streamableHttp`（官方推薦）
2. URL 端點改為 `/mcp-server/mcp`
3. 超時時間增加到 120 秒

---

## 後續步驟

1. **立即執行**: 修改 `.bob/settings.json` 使用方案 1（Streamable HTTP）
2. **如果仍有問題**: 執行方案 2（調整 Jenkins keep-alive）
3. **驗證**: 使用健康檢查端點確認服務狀態
4. **測試**: 重新嘗試連接 Jenkins MCP Server

---

## 參考資料

- [Jenkins MCP Server 官方文檔](https://plugins.jenkins.io/mcp-server/)
- [MCP 協議介紹](https://modelcontextprotocol.io)
- 配置文件位置: `C:\workspacce\qse-gcm-jenkins-automation\config\jenkins-mcp-server-config.md`
