@echo off
chcp 65001 >nul
echo ============================================
echo  OpenClaw 监控自愈包 - 一键安装
echo ============================================
echo.

set INSTALL_DIR=%USERPROFILE%\.openclaw

:: 第一步：复制脚本到用户目录
if not exist "%INSTALL_DIR%" mkdir "%INSTALL_DIR%"
copy /Y "%~dp0clean-session-locks.ps1" "%INSTALL_DIR%\" >nul
copy /Y "%~dp0gateway-health-monitor.ps1" "%INSTALL_DIR%\" >nul
echo [1/3] 脚本已复制到 %INSTALL_DIR%

:: 第二步：注册计划任务（每1分钟跑一次）
schtasks /create /tn "OpenClaw Lock Cleaner" /tr "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"%INSTALL_DIR%\clean-session-locks.ps1\"" /sc MINUTE /mo 1 /f >nul
echo [2/3] 计划任务已注册（每1分钟）

:: 第三步：立即跑一次测试
schtasks /run /tn "OpenClaw Lock Cleaner" >nul
echo [3/3] 已触发首次运行

echo.
echo ============================================
echo  安装完成！
echo.
echo  检查日志：
echo    %INSTALL_DIR%\lock-cleaner.log   （清洁工）
echo    %INSTALL_DIR%\monitor.log        （监控）
echo.
echo  注意：本脚本只在安装时用一次。
echo  以后重启电脑，计划任务会自动跑，不用再装。
echo ============================================
pause
