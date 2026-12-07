@ECHO OFF
REM GoodbyeDPI-TR menusunu (veya verilen komutu) yonetici olarak calistirir.
SET "GDPI_PS1=%~dp0gdpi-tr.ps1"
SET "GDPI_ARGS=%*"
REM Tam yollar: calisma klasorundeki sahte powershell.exe veya net.exe kullanilamaz.
SET "GDPI_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
REM 32 bit bir programdan acildiysa System32 yonlendirilir; 64 bit PowerShell Sysnative ile acilir.
IF EXIST "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" SET "GDPI_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%SystemRoot%\System32\net.exe" SESSION >NUL 2>&1
IF ERRORLEVEL 1 GOTO yukselt
"%GDPI_PS%" -NoProfile -ExecutionPolicy Bypass -File "%GDPI_PS1%" %*
PAUSE
EXIT /B

:yukselt
REM Yol ve argumanlar ortam degiskeninden okunur; tirnak ve kesme isareti sorun cikarmaz.
REM $PSHOME 64 bit PowerShell'in kendi klasorudur; Sysnative yolu 64 bit surecte bulunmaz.
"%GDPI_PS%" -NoProfile -Command "Start-Process -Verb RunAs -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -NoExit -File \"' + $env:GDPI_PS1 + '\" ' + $env:GDPI_ARGS)"
