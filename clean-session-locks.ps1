# ============================================================
# OpenClaw 清洁工 - 清理卡死的孤儿锁文件（兜底）
# 每1分钟由计划任务触发
#
# 配置区（换机器只需要改这里）：
# ============================================================

# OpenClaw 数据目录（即 .openclaw 文件夹所在位置）
$openclawHome = "D:\OpenClaw_A\.openclaw"

# 你的 Windows 用户目录
$userHome = "C:\Users\YUYAN"

# 锁超时阈值（秒）：超过这个时间还没删的锁 = 卡死
# 注意：必须大于 gateway-health-monitor.ps1 里的检测阈值
$maxAgeSeconds = 120

# 日志文件位置
$logFile = "$userHome\.openclaw\lock-cleaner.log"

# ============================================================
# 以下不用改
# ============================================================

$agents = @(
    "$userHome\.openclaw\agents\main\sessions",
    "$userHome\.openclaw\agents\workbuddy\sessions",
    "$openclawHome\agents\main\sessions",
    "$openclawHome\agents\workbuddy\sessions"
)

$now = Get-Date
$cleaned = 0

foreach ($dir in $agents) {
    if (-not (Test-Path $dir)) { continue }
    $locks = Get-ChildItem "$dir\*.lock" -ErrorAction SilentlyContinue
    foreach ($lock in $locks) {
        $ageSeconds = ($now - $lock.LastWriteTime).TotalSeconds
        if ($ageSeconds -ge $maxAgeSeconds) {
            Remove-Item $lock.FullName -Force -ErrorAction SilentlyContinue
            $cleaned++
        }
    }
}

if ($cleaned -gt 0) {
    $timestamp = $now.ToString("yyyy-MM-dd HH:mm:ss")
    "$timestamp - Cleaned $cleaned stale .lock file(s)" | Out-File -FilePath $logFile -Append
}

# 顺便跑监控脚本（先删锁，再检测，所以本脚本阈值必须比监控大）
& "$userHome\.openclaw\gateway-health-monitor.ps1"
