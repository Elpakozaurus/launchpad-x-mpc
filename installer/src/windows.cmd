@echo off
chcp 65001 >nul
title Launchpad X - MPC
set "SSH=ssh"
if exist "%WINDIR%\System32\OpenSSH\ssh.exe" set "SSH=%WINDIR%\System32\OpenSSH\ssh.exe"
if exist "%WINDIR%\Sysnative\OpenSSH\ssh.exe" set "SSH=%WINDIR%\Sysnative\OpenSSH\ssh.exe"
"%SSH%" -V >nul 2>&1
if errorlevel 1 goto nossh

echo === Установка профиля Launchpad X на MPC, прошивка 3.11 и новее ===
echo На MPC должен быть включён Developer Mode, MPC и компьютер в одной сети.
set "IP="
set /p "IP=IP-адрес MPC: "
if not defined IP goto badip
echo %IP%| findstr /r /x "[0-9A-Za-z][0-9A-Za-z.-]*" >nul
if errorlevel 1 goto badip

"%SSH%" -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new root@%IP% "sh -s install" < "%~dp0payload.sh"
if errorlevel 255 goto noconnect
if errorlevel 1 goto end

echo.
echo Чтобы MPC загрузил профиль, нужно перезапустить программу MPC.
echo Несохранённые изменения проекта пропадут.
set "ANSWER=n"
set /p "ANSWER=Перезапустить сейчас? [y/N]: "
if /i not "%ANSWER%"=="y" goto later
"%SSH%" root@%IP% "systemctl restart acvs"
if errorlevel 1 goto later
echo MPC перезапускается. Подключите Launchpad X.
goto end

:later
echo Перезапустите MPC позже.
goto end
:badip
echo Неверный адрес.
goto end
:noconnect
echo Не удалось подключиться по SSH.
goto end
:nossh
echo Не найден ssh. Включите "Клиент OpenSSH" в дополнительных компонентах Windows.
:end
echo.
pause
