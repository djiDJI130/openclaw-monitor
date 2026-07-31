OpenClaw 监控自愈包
====================
治 OpenClaw 的 orphan-self-pid 锁卡死 bug，让 bot 挂了自动爬起来。

【包含文件】
  install.bat                    一键安装（复制脚本 + 注册计划任务）
  clean-session-locks.ps1        清洁工：删超过120秒的孤儿锁（兜底）
  gateway-health-monitor.ps1     监控：检测卡死/断连，自动重启 Gateway

【原理】
  Gateway 处理消息前写锁、处理完删锁（正常毫秒级）。
  orphan-self-pid bug = 锁挂上忘了删，新消息全被挡住 → bot 哑。
  监控每1分钟检测：锁存在超过90秒 = 卡死 → 清 session + 杀进程 + 重启。

【安装步骤】
  1. 修改两个 .ps1 文件顶部"配置区"：
     - $openclawHome  = OpenClaw 数据目录（.openclaw 所在路径）
     - $userHome      = Windows 用户目录（如 C:\Users\你的用户名）
     - gateway-health-monitor.ps1 里 $gatewayPort = 你的端口（默认18789）
  2. 右键 install.bat → 以管理员身份运行
  3. 完事。以后开机自动跑，不用管。

【验证】
  运行后看两个日志：
    %USERPROFILE%\.openclaw\lock-cleaner.log  （清洁工记录）
    %USERPROFILE%\.openclaw\monitor.log       （监控记录）
  想测试自愈：手动造一个假锁，1分钟内监控应该检测并重启：
    powershell -Command "New-Item -Path D:\路径\.openclaw\agents\main\sessions\test.lock"
    然后改这个文件的修改时间到2分钟前，等监控抓。

【注意】
  - 只适用于 OpenClaw 环境，其他 bot 框架没有这套锁机制
  - 监控阈值90秒、清洁工阈值120秒：清洁工必须比监控大，否则锁先被删，监控检测不到
  - 需要 Win10/11（用到 curl.exe）
  - 两台脚本里的路径都是硬编码，换机器必须改配置区，不能偷懒
