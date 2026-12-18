@echo off
rem ArkUI-X 的 ace 工具会调用工程根目录的 hvigorw；本工程不自带 hvigor 包装器，
rem 这里转发给 DevEco Studio 自带的 hvigorw（与 build-and-install.sh 用的是同一套）。
setlocal
set "DEVECO_DIR=D:\Develop\DevEco Studio"
if defined DEVECO_SDK_HOME (
  for %%I in ("%DEVECO_SDK_HOME%\..") do set "DEVECO_DIR=%%~fI"
)
if not exist "%DEVECO_DIR%\tools\hvigor\bin\hvigorw.bat" (
  echo hvigorw.bat: DevEco Studio not found at %DEVECO_DIR% 1>&2
  exit /b 1
)
call "%DEVECO_DIR%\tools\hvigor\bin\hvigorw.bat" %*