@echo off
rem Runs ct.py with the right Python: the skill's private one when installed, this checkout's .venv, the per-user one
rem from ct setup (%LOCALAPPDATA%\checkthat\venv), else py or python. Same search as tools\ct on macOS and Linux.
rem Use it as: ct validate plans\x.yaml    (put this folder on the PATH, or call it by its full path)
rem Each exit is on its own line, outside any ( ) block: cmd expands %ERRORLEVEL% in a block before the block runs.
setlocal
set "HERE=%~dp0"
for %%I in ("%HERE%..") do set "ROOT=%%~fI"
for %%I in ("%ROOT%\..") do set "PARENT=%%~fI"
set "PY="
for %%P in ("%ROOT%\.venv\Scripts\python.exe" "%PARENT%\.venv\Scripts\python.exe" "%LOCALAPPDATA%\checkthat\venv\Scripts\python.exe") do (
    if not defined PY if exist %%P set "PY=%%~P"
)
if defined PY goto venv
where py >nul 2>nul
if errorlevel 1 goto plain
py -3 "%HERE%ct.py" %*
exit /b %ERRORLEVEL%
:venv
"%PY%" "%HERE%ct.py" %*
exit /b %ERRORLEVEL%
:plain
python "%HERE%ct.py" %*
exit /b %ERRORLEVEL%
