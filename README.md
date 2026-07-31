# OpenClaw 监控自愈包

针对 OpenClaw Gateway 的 `orphan-self-pid` / session 冲突 bug 的自动化兜底方案。

## 问题

OpenClaw Gateway 处理消息时会写锁文件（正常毫秒级删除）。但 `orphan-self-pid` bug 会导致锁文件变成孤儿——进程活着但认不出自己的锁，新消息全部被跳过，bot 直接哑火。光删锁没用，因为 Gateway 内存里的会话状态已经烂了。

## 方案

每 1 分钟通过 Windows 计划任务跑两个脚本：

```
定时任务（每1分钟）
  ├─ clean-session-locks.ps1    清洁工：删超过120秒的旧锁（兜底）
  └→ gateway-health-monitor.ps1 监控：锁存在超90秒 = 卡死 → 清session + 杀进程 + 干净重启
```

### 三道检测

| 检测 | 逻辑 | 命中后 |
|------|------|--------|
| ① 进程活着吗 | 端口 18789 是否有 LISTEN | 否 → 直接拉起 |
| ② 锁卡死吗 | 锁文件存在超过 90 秒（正常毫秒级） | 清空 session + 杀进程 + 重启 |
| ③ 飞书频道断没断 | curl 查 /api/status | 断了 → 重启 |

### 关键设计

- **不依赖日志时间窗口**：错误日志是一次性的，卡死后不再写新日志，靠日志检测会漏。直接看锁文件年龄，铁证。
- **清洁工阈值(120s) > 监控阈值(90s)**：监控先手抓卡死锁，清洁工兜底防锁堆积，避免清洁工先删锁导致监控漏检。
- **重启前清空 `.jsonl` 会话文件**：旧会话记忆就是烂的，不清干净重启后还会炸。

## 安装

1. 编辑两个 `.ps1` 文件顶部的配置区（`$openclawHome` / `$userHome` / `$gatewayPort`）
2. 右键 `install.bat` **以管理员身份运行**（复制脚本 + 注册计划任务）
3. 完事

详细说明见 `使用说明.txt`。

## 验证

造一个假锁测试自愈：

```powershell
touch -d "2 minutes ago" <agent>/sessions/test-stale.lock
```

等监控下一轮跑，日志（`monitor.log`）应显示：

```
Stale lock detected: test-stale.lock (age=126s)
Cleaning sessions and restarting...
Gateway started successfully
```

## 卸载

```powershell
schtasks /delete /tn "OpenClaw Lock Cleaner" /f
```

## License

MIT
