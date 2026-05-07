#!/usr/bin/env groovy
/**
 * QSE → GCM 自動化掃描 Pipeline
 * 
 * 架構:
 *   Jenkins Master (Linux) → Jenkins Agent (Linux) → SSH → QSE Windows
 *                          ↓
 *                       GCM REST API (10.107.85.165:31443)
 * 
 * 流程:
 *   1. Clone target repo
 *   2. SSH 到 QSE Windows 執行掃描
 *   3. 從 QSE Windows 下載 JSON 結果
 *   4. 上傳到 GCM (從 Linux Agent)
 *   5. 驗證 import 狀態
 *   6. 發送 Email 通知
 */

pipeline {
    agent {
        label 'linux'  // 指定 Linux Agent
    }
    
    parameters {
        string(
            name: 'TARGET_REPO',
            defaultValue: '',
            description: 'Git repository URL to scan (e.g., https://git.example.com/project/repo.git)'
        )
        string(
            name: 'BRANCH',
            defaultValue: 'main',
            description: 'Branch to scan'
        )
        string(
            name: 'NOTIFY_TO',
            defaultValue: 'team@example.com',
            description: 'Email recipients (comma-separated)'
        )
        choice(
            name: 'SCAN_TYPE',
            choices: ['both', 'discovery', 'analytics'],
            description: 'Type of scan to perform'
        )
    }
    
    environment {
        // QSE Windows 主機設定
        QSE_HOST = '10.107.85.xxx'  // 請修改為實際 IP
        QSE_USER = credentials('qse-ssh-user')  // Jenkins credential ID
        QSE_CLI_PATH = '/c/Downloads/IBM QSE 2.2.4/IBM_QSE_2.2.4_CLI_EN'
        
        // GCM 設定
        GCM_HOST = '10.107.85.165:31443'
        GCM_KEYCLOAK = credentials('gcm-keycloak')  // username:password
        GCM_CLIENT_SECRET = credentials('gcm-client-secret')
        
        // 工作目錄
        WORKSPACE_DIR = "${WORKSPACE}"
        QSE_OUTPUT_DIR = '/c/temp/qse-output'
        LOCAL_OUTPUT_DIR = "${WORKSPACE}/qse-results"
        
        // 掃描設定
        REPO_NAME = "${params.TARGET_REPO.tokenize('/').last().replace('.git', '')}"
        TIMESTAMP = "${new Date().format('yyyyMMdd-HHmmss')}"
    }
    
    options {
        timestamps()
        timeout(time: 2, unit: 'HOURS')
        buildDiscarder(logRotator(numToKeepStr: '30'))
        disableConcurrentBuilds()
    }
    
    stages {
        stage('Validate Parameters') {
            steps {
                script {
                    echo "=========================================="
                    echo "QSE → GCM 自動化掃描 Pipeline"
                    echo "=========================================="
                    echo "Target Repo:  ${params.TARGET_REPO}"
                    echo "Branch:       ${params.BRANCH}"
                    echo "Scan Type:    ${params.SCAN_TYPE}"
                    echo "Notify To:    ${params.NOTIFY_TO}"
                    echo "Timestamp:    ${TIMESTAMP}"
                    echo "=========================================="
                    
                    if (!params.TARGET_REPO) {
                        error("TARGET_REPO parameter is required")
                    }
                }
            }
        }
        
        stage('Clone Repository') {
            steps {
                script {
                    echo "[1/7] Cloning repository..."
                    
                    // 清理舊的 workspace
                    sh "rm -rf ${WORKSPACE_DIR}/target-repo"
                    
                    // Clone repository
                    dir("${WORKSPACE_DIR}/target-repo") {
                        git branch: params.BRANCH,
                            url: params.TARGET_REPO,
                            credentialsId: 'git-credentials'  // 如果需要認證
                    }
                    
                    echo "✓ Repository cloned successfully"
                }
            }
        }
        
        stage('Prepare QSE Windows') {
            steps {
                script {
                    echo "[2/7] Preparing QSE Windows host..."
                    
                    // 在 QSE Windows 上建立輸出目錄
                    sshCommand remote: [
                        name: 'qse-windows',
                        host: env.QSE_HOST,
                        user: env.QSE_USER_USR,
                        password: env.QSE_USER_PSW,
                        allowAnyHosts: true
                    ], command: """
                        mkdir -p ${QSE_OUTPUT_DIR}/${REPO_NAME}
                        rm -rf ${QSE_OUTPUT_DIR}/${REPO_NAME}/*
                    """
                    
                    echo "✓ QSE Windows prepared"
                }
            }
        }
        
        stage('Upload Code to QSE') {
            steps {
                script {
                    echo "[3/7] Uploading code to QSE Windows..."
                    
                    // 使用 scp 上傳程式碼到 QSE Windows
                    sh """
                        sshpass -p '${QSE_USER_PSW}' scp -r \
                            -o StrictHostKeyChecking=no \
                            ${WORKSPACE_DIR}/target-repo \
                            ${QSE_USER_USR}@${QSE_HOST}:${QSE_OUTPUT_DIR}/${REPO_NAME}/
                    """
                    
                    echo "✓ Code uploaded to QSE Windows"
                }
            }
        }
        
        stage('Run QSE Scan') {
            steps {
                script {
                    echo "[4/7] Running QSE scan on Windows..."
                    
                    def scanCommands = []
                    
                    // API Discovery Scan
                    if (params.SCAN_TYPE in ['both', 'discovery']) {
                        scanCommands << """
                            cd '${QSE_CLI_PATH}' && \
                            ./cli.sh -i ${QSE_OUTPUT_DIR}/${REPO_NAME}/target-repo \
                                -l .java \
                                -o ${QSE_OUTPUT_DIR}/${REPO_NAME}/discovery_${TIMESTAMP}
                        """
                    }
                    
                    // Cryptography Analytics Scan
                    if (params.SCAN_TYPE in ['both', 'analytics']) {
                        scanCommands << """
                            cd '${QSE_CLI_PATH}' && \
                            ./cli.sh -i ${QSE_OUTPUT_DIR}/${REPO_NAME}/target-repo \
                                -l .java \
                                -da \
                                -o ${QSE_OUTPUT_DIR}/${REPO_NAME}/analytics_${TIMESTAMP}
                        """
                    }
                    
                    // 執行掃描
                    scanCommands.each { cmd ->
                        sshCommand remote: [
                            name: 'qse-windows',
                            host: env.QSE_HOST,
                            user: env.QSE_USER_USR,
                            password: env.QSE_USER_PSW,
                            allowAnyHosts: true
                        ], command: cmd
                    }
                    
                    echo "✓ QSE scan completed"
                }
            }
        }
        
        stage('Download Scan Results') {
            steps {
                script {
                    echo "[5/7] Downloading scan results from QSE Windows..."
                    
                    // 建立本地輸出目錄
                    sh "mkdir -p ${LOCAL_OUTPUT_DIR}"
                    
                    // 下載掃描結果
                    sh """
                        sshpass -p '${QSE_USER_PSW}' scp -r \
                            -o StrictHostKeyChecking=no \
                            ${QSE_USER_USR}@${QSE_HOST}:${QSE_OUTPUT_DIR}/${REPO_NAME}/* \
                            ${LOCAL_OUTPUT_DIR}/
                    """
                    
                    // 列出下載的檔案
                    sh "ls -lah ${LOCAL_OUTPUT_DIR}"
                    
                    echo "✓ Scan results downloaded"
                }
            }
        }
        
        stage('Upload to GCM') {
            steps {
                script {
                    echo "[6/7] Uploading results to GCM..."
                    
                    // 取得 GCM access token
                    def tokenResponse = sh(
                        script: """
                            curl -k -s -X POST \
                                'https://${GCM_HOST}/auth/realms/gcm/protocol/openid-connect/token' \
                                -H 'Content-Type: application/x-www-form-urlencoded' \
                                -d 'grant_type=password' \
                                -d 'client_id=gcm-client' \
                                -d 'client_secret=${GCM_CLIENT_SECRET}' \
                                -d 'username=${GCM_KEYCLOAK_USR}' \
                                -d 'password=${GCM_KEYCLOAK_PSW}'
                        """,
                        returnStdout: true
                    ).trim()
                    
                    def token = readJSON(text: tokenResponse).access_token
                    
                    // 上傳 Discovery findings
                    if (params.SCAN_TYPE in ['both', 'discovery']) {
                        def discoveryFile = sh(
                            script: "find ${LOCAL_OUTPUT_DIR}/discovery_${TIMESTAMP} -name '*.json' | head -1",
                            returnStdout: true
                        ).trim()
                        
                        if (discoveryFile) {
                            def uploadResponse = sh(
                                script: """
                                    curl -k -s -X POST \
                                        'https://${GCM_HOST}/ibm/api/v2/assetinventory/import-profiles/upload' \
                                        -H 'Authorization: Bearer ${token}' \
                                        -H 'Content-Type: application/json' \
                                        -d @${discoveryFile}
                                """,
                                returnStdout: true
                            ).trim()
                            
                            def runId = readJSON(text: uploadResponse).runId
                            env.DISCOVERY_RUN_ID = runId
                            echo "Discovery run ID: ${runId}"
                        }
                    }
                    
                    // 上傳 Analytics findings
                    if (params.SCAN_TYPE in ['both', 'analytics']) {
                        def analyticsFile = sh(
                            script: "find ${LOCAL_OUTPUT_DIR}/analytics_${TIMESTAMP} -name '*.json' | head -1",
                            returnStdout: true
                        ).trim()
                        
                        if (analyticsFile) {
                            def uploadResponse = sh(
                                script: """
                                    curl -k -s -X POST \
                                        'https://${GCM_HOST}/ibm/api/v2/assetinventory/import-profiles/upload' \
                                        -H 'Authorization: Bearer ${token}' \
                                        -H 'Content-Type: application/json' \
                                        -d @${analyticsFile}
                                """,
                                returnStdout: true
                            ).trim()
                            
                            def runId = readJSON(text: uploadResponse).runId
                            env.ANALYTICS_RUN_ID = runId
                            echo "Analytics run ID: ${runId}"
                        }
                    }
                    
                    echo "✓ Results uploaded to GCM"
                }
            }
        }
        
        stage('Verify Import Status') {
            steps {
                script {
                    echo "[7/7] Verifying import status..."
                    
                    // 取得新的 token (以防過期)
                    def tokenResponse = sh(
                        script: """
                            curl -k -s -X POST \
                                'https://${GCM_HOST}/auth/realms/gcm/protocol/openid-connect/token' \
                                -H 'Content-Type: application/x-www-form-urlencoded' \
                                -d 'grant_type=password' \
                                -d 'client_id=gcm-client' \
                                -d 'client_secret=${GCM_CLIENT_SECRET}' \
                                -d 'username=${GCM_KEYCLOAK_USR}' \
                                -d 'password=${GCM_KEYCLOAK_PSW}'
                        """,
                        returnStdout: true
                    ).trim()
                    
                    def token = readJSON(text: tokenResponse).access_token
                    
                    // 驗證 Discovery import
                    if (env.DISCOVERY_RUN_ID) {
                        waitUntil {
                            def statusResponse = sh(
                                script: """
                                    curl -k -s -X GET \
                                        'https://${GCM_HOST}/ibm/api/v2/assetinventory/import-profiles/run-status/${env.DISCOVERY_RUN_ID}' \
                                        -H 'Authorization: Bearer ${token}'
                                """,
                                returnStdout: true
                            ).trim()
                            
                            def status = readJSON(text: statusResponse).status
                            echo "Discovery import status: ${status}"
                            
                            if (status == 'FAILED') {
                                error("Discovery import failed")
                            }
                            
                            return status == 'COMPLETED'
                        }
                    }
                    
                    // 驗證 Analytics import
                    if (env.ANALYTICS_RUN_ID) {
                        waitUntil {
                            def statusResponse = sh(
                                script: """
                                    curl -k -s -X GET \
                                        'https://${GCM_HOST}/ibm/api/v2/assetinventory/import-profiles/run-status/${env.ANALYTICS_RUN_ID}' \
                                        -H 'Authorization: Bearer ${token}'
                                """,
                                returnStdout: true
                            ).trim()
                            
                            def status = readJSON(text: statusResponse).status
                            echo "Analytics import status: ${status}"
                            
                            if (status == 'FAILED') {
                                error("Analytics import failed")
                            }
                            
                            return status == 'COMPLETED'
                        }
                    }
                    
                    echo "✓ All imports completed successfully"
                }
            }
        }
    }
    
    post {
        success {
            script {
                def gcmUrl = "https://${GCM_HOST}/ibm/ui/asset-inventory"
                
                emailext(
                    to: params.NOTIFY_TO,
                    subject: "[GCM-Scan] ✅ ${REPO_NAME} 掃描完成",
                    body: """
                        <h2>QSE 掃描結果</h2>
                        <hr>
                        <table>
                            <tr><td><b>Repository:</b></td><td>${REPO_NAME}</td></tr>
                            <tr><td><b>Branch:</b></td><td>${params.BRANCH}</td></tr>
                            <tr><td><b>Scan Type:</b></td><td>${params.SCAN_TYPE}</td></tr>
                            <tr><td><b>Timestamp:</b></td><td>${TIMESTAMP}</td></tr>
                            ${env.DISCOVERY_RUN_ID ? "<tr><td><b>Discovery Run:</b></td><td>${env.DISCOVERY_RUN_ID}</td></tr>" : ""}
                            ${env.ANALYTICS_RUN_ID ? "<tr><td><b>Analytics Run:</b></td><td>${env.ANALYTICS_RUN_ID}</td></tr>" : ""}
                        </table>
                        <hr>
                        <p><a href="${gcmUrl}">查看 GCM 詳細結果</a></p>
                        <p><a href="${BUILD_URL}">查看 Jenkins Build</a></p>
                    """,
                    mimeType: 'text/html'
                )
            }
        }
        
        failure {
            script {
                emailext(
                    to: params.NOTIFY_TO,
                    subject: "[GCM-Scan] ❌ ${REPO_NAME} 掃描失敗",
                    body: """
                        <h2>QSE 掃描失敗</h2>
                        <hr>
                        <table>
                            <tr><td><b>Repository:</b></td><td>${REPO_NAME}</td></tr>
                            <tr><td><b>Branch:</b></td><td>${params.BRANCH}</td></tr>
                            <tr><td><b>Failed Stage:</b></td><td>${env.STAGE_NAME}</td></tr>
                        </table>
                        <hr>
                        <h3>排查建議:</h3>
                        <ol>
                            <li>檢查 <a href="${BUILD_URL}/console">Jenkins Console Log</a></li>
                            <li>確認 QSE Windows 主機可連線</li>
                            <li>檢查 GCM API 狀態</li>
                            <li>查看 GCM data quality report</li>
                        </ol>
                        <hr>
                        <p><a href="${BUILD_URL}">查看 Jenkins Build</a></p>
                    """,
                    mimeType: 'text/html',
                    attachLog: true
                )
            }
        }
        
        always {
            script {
                // 清理 QSE Windows 上的暫存檔案
                try {
                    sshCommand remote: [
                        name: 'qse-windows',
                        host: env.QSE_HOST,
                        user: env.QSE_USER_USR,
                        password: env.QSE_USER_PSW,
                        allowAnyHosts: true
                    ], command: """
                        rm -rf ${QSE_OUTPUT_DIR}/${REPO_NAME}
                    """
                } catch (Exception e) {
                    echo "Warning: Failed to cleanup QSE Windows: ${e.message}"
                }
                
                // 清理本地 workspace
                cleanWs()
            }
        }
    }
}
