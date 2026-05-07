# Jenkins MCP 配置說明

## ✅ 已完成
- Jenkins MCP 配置已新增到 `C:\workspacce\.bob\settings.json`

## 📋 待完成步驟

### 步驟 1：產生 Jenkins API Token

1. 開啟瀏覽器訪問：http://10.107.85.173:8080
2. 登入 Jenkins（使用您的管理員帳號）
3. 點擊右上角使用者名稱 → **"Configure"**
4. 捲動到 **"API Token"** 區段
5. 點擊 **"Add new Token"**
6. 輸入名稱：`bob-shell-mcp`
7. 點擊 **"Generate"**
8. **立即複製 token**（只會顯示一次！）

### 步驟 2：編碼憑證為 Base64

**在 PowerShell 執行以下命令**：

```powershell
# 替換成您的實際使用者名稱和剛才複製的 token
$username = "您的Jenkins使用者名稱"
$token = "剛才複製的API_Token"

# 產生 Base64 編碼
$credentials = "${username}:${token}"
$bytes = [System.Text.Encoding]::UTF8.GetBytes($credentials)
$base64 = [Convert]::ToBase64String($bytes)

# 顯示結果
Write-Host "Base64 編碼結果："
Write-Host $base64
Write-Host ""
Write-Host "請複製上面的 Base64 字串"
```

### 步驟 3：更新 settings.json

1. 開啟檔案：`C:\workspacce\.bob\settings.json`
2. 找到這一行：
   ```json
   "Authorization": "Basic <REPLACE_WITH_YOUR_BASE64_CREDENTIALS>"
   ```
3. 將 `<REPLACE_WITH_YOUR_BASE64_CREDENTIALS>` 替換成步驟 2 產生的 Base64 字串
4. 儲存檔案

**範例**（假設 Base64 是 `YWRtaW46MTIzNDU2`）：
```json
"Authorization": "Basic YWRtaW46MTIzNDU2"
```

### 步驟 4：重啟 Bob Shell

1. 關閉目前的 Bob Shell 視窗
2. 重新開啟 Bob Shell

### 步驟 5：驗證連線

在 Bob Shell 中輸入：
```
列出所有 Jenkins jobs
```

**預期結果**：Bob 會使用 `jenkins_get_jobs` 工具列出 Jenkins 上的所有 jobs

## 🎯 可用的 Jenkins 工具

配置完成後，您可以使用以下工具：

### Job 管理
- `jenkins_get_jobs` - 列出所有 jobs
- `jenkins_get_job` - 取得特定 job 詳情
- `jenkins_trigger_build` - 觸發 build（支援參數化 build）

### Build 操作
- `jenkins_get_build` - 取得 build 資訊
- `jenkins_get_build_log` - 取得 console log
- `jenkins_search_build_log` - 搜尋 log 內容
- `jenkins_rebuild_build` - 重新執行 build
- `jenkins_update_build` - 更新 build 描述

### 測試結果
- `jenkins_get_test_results` - 取得測試結果

### 系統狀態
- `jenkins_who_am_i` - 查看當前使用者
- `jenkins_get_status` - 查看 Jenkins 狀態

## 🔍 故障排除

### 問題 1：連線失敗
**檢查項目**：
1. 確認 Jenkins 可訪問：
   ```powershell
   curl http://10.107.85.173:8080/mcp-health
   ```
   應該回傳 HTTP 200

2. 確認 MCP plugin 已啟用：
   - 訪問 Jenkins → Manage Jenkins → Plugins
   - 搜尋 "MCP Server Plugin"
   - 確認已安裝且啟用

3. 檢查 Base64 編碼：
   - 格式必須是 `username:token` 的 base64
   - 不要有多餘的空格或換行

### 問題 2：認證失敗
**可能原因**：
- API Token 錯誤或已過期
- Base64 編碼格式不正確
- 使用者名稱錯誤

**解決方法**：
1. 重新產生 API Token
2. 重新執行步驟 2 的 Base64 編碼
3. 確認使用者名稱正確（區分大小寫）

### 問題 3：工具無法使用
**檢查項目**：
1. 確認 Bob Shell 已重啟
2. 檢查 settings.json 的 JSON 格式是否正確
3. 查看 Bob Shell 的錯誤訊息

## 📚 相關文件

- [Jenkins MCP Server Plugin 文檔](https://github.com/jenkinsci/mcp-server-plugin)
- [QSE → GCM Pipeline 規劃](../qse-gcm-pipeline-plan.md)
- [Bob Shell MCP 配置指南](https://docs.bobshell.io/mcp)

## 🎉 完成後

完成所有步驟後，您就可以：
1. 透過 Bob Shell 管理 Jenkins jobs
2. 查詢 build 狀態和 logs
3. 觸發自動化 pipeline
4. 開始實作 QSE → GCM 自動化流程

---

**配置檔案位置**：
- Bob Shell 設定：`C:\workspacce\.bob\settings.json`
- 本說明文件：`C:\workspacce\qse-gcm-jenkins-automation\config\jenkins-mcp-setup.md`
