# ============================================================
# OpenClaw 监控脚本 - 检测 Gateway 卡死/断连，自动重启
# 被 clean-session-locks.ps1 调用，每1分钟跑一次
#
# 配置区（换机器只需要改这里）：
# ============================================================

# OpenClaw 数据目录（即 .openclaw 文件夹所在位置）
$openclawHome = "D:\OpenClaw_A\.openclaw"

# 你的 Windows 用户目录
$userHome = "C:\Users\YUYAN"

# Gateway 监听端口
$gatewayPort = 18789

# 锁卡死检测阈值（秒）：正常锁毫秒级释放，超过这个时间 = 卡死
$staleThreshold = 90

# curl 绝对路径（Win10/11 都有，Win7 没有）
$curl = "C:\Windows\System32\curl.exe"

# ============================================================
# 以下不用改
# ============================================================

$dir = $openclawHome
$port = $gatewayPort
$logFile = "$userHome\.openclaw\monitor.log"
$gatewayLogDir = "$userHome\AppData\Local\Temp\openclaw"
$gatewayLog = "$gatewayLogDir\openclaw-$(Get-Date -Format 'yyyy-MM-dd').log"
# 如果今天的不存在就扫所有log文件取最新的
if (-not (Test-Path $gatewayLog)) {
    $latest = Get-ChildItem "$gatewayLogDir\*.log" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($latest) { $gatewayLog = $latest.FullName }
}

function Log { param($m)
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$ts - $m" | Out-File $logFile -Append
}

function Get-GwPid {
    $r = netstat -ano | findstr ":$port " | findstr LISTEN
    if ($r) { return ($r.Trim() -split '\s+')[-1] }
    return $null
}

function Stop-Gw { param($p)
    Log "Stopping Gateway (PID: $p)..."
    Stop-Process -Id $p -Force -ErrorAction SilentlyContinue
    Start-Sleep 3
    $sessionDirs = @(
        "$userHome\.openclaw\agents\main\sessions",
        "$userHome\.openclaw\agents\workbuddy\sessions",
        "$dir\agents\main\sessions",
        "$dir\agents\workbuddy\sessions"
    )
    foreach ($d in $sessionDirs) {
        if (Test-Path $d) {
            Remove-Item "$d\*.lock" -Force -ErrorAction SilentlyContinue
            Remove-Item "$d\*.jsonl" -Force -ErrorAction SilentlyContinue
        }
    }
    Log "Gateway stopped. Session files and locks cleaned."
}

function Start-Gw {
    Log "Gateway not running. Starting..."
    Start-Process cmd -ArgumentList "/c cd /d $dir && openclaw gateway run" -WindowStyle Hidden
    Start-Sleep 12
    $p = Get-GwPid
    if ($p) { Log "Gateway started successfully (PID: $p)" }
    else {
        # 重试一次
        Start-Sleep 10
        $p = Get-GwPid
        if ($p) { Log "Gateway started on retry (PID: $p)" }
        else { Log "FAILED to start Gateway after 2 attempts!" }
    }
}

function Restart-Gw { param($reason,$p)
    Log "$reason Restarting Gateway (PID: $p)..."
    Stop-Gw $p
    Start-Gw
}

# Main
$gPid = Get-GwPid

if (-not $gPid) {
    Start-Gw
    exit
}

# 检测1: health端点（用curl代替Invoke-WebRequest，避免卡死）
$healthy = $false
$code = & $curl -s -o nul -w "%{http_code}" --max-time 5 "http://127.0.0.1:$port/health" 2>$null
if ($code -eq "200") { $healthy = $true }
if (-not $healthy) {
    Restart-Gw "Gateway not responding to health check." $gPid
    exit
}

# 检测2: 锁文件是否卡死（不用日志时间窗口——错误日志是一次性的，窗口会滑过漏检）
$staleLockFound = $false
$now = Get-Date
$sessionDirs = @(
    "$userHome\.openclaw\agents\main\sessions",
    "$userHome\.openclaw\agents\workbuddy\sessions",
    "$dir\agents\main\sessions",
    "$dir\agents\workbuddy\sessions"
)
foreach ($sd in $sessionDirs) {
    if (-not (Test-Path $sd)) { continue }
    $locks = Get-ChildItem "$sd\*.lock" -ErrorAction SilentlyContinue
    foreach ($l in $locks) {
        $ageSec = ($now - $l.LastWriteTime).TotalSeconds
        if ($ageSec -gt $staleThreshold) {
            $staleLockFound = $true
            Log "Stale lock detected: $($l.Name) (age=$([math]::Round($ageSec))s)"
        }
    }
}
if ($staleLockFound) {
    Log "Stale lock(s) detected. Cleaning sessions and restarting..."
    foreach ($sd in $sessionDirs) {
        if (Test-Path $sd) {
            Remove-Item "$sd\*.jsonl" -Force -ErrorAction SilentlyContinue
            Remove-Item "$sd\*.jsonl.lock" -Force -ErrorAction SilentlyContinue
            Remove-Item "$sd\*.lock" -Force -ErrorAction SilentlyContinue
        }
    }
    Log "Session files and locks cleaned"
    Restart-Gw "Stale locks detected." $gPid
    exit
}

# 检测3: 飞书频道（用curl检测）
$statusText = & $curl -s --max-time 5 "http://127.0.0.1:$port/api/status" 2>$null
if ($statusText -match "feishu.*(?:disconnected|error|stopped)") {
    Restart-Gw "Feishu channel unhealthy." $gPid
    exit
}
