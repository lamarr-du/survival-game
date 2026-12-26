@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "engine=%GODOT_47_EXE%"
if not defined engine (
    for %%D in (D C E) do (
        for %%F in ("%%D:\Software\Godot_v4.7.2-stable\Godot_v4.7.2-stable_win64.exe") do (
            if not defined engine if exist "%%~F" set "engine=%%~F"
        )
    )
)
if not exist "%engine%" (
    echo Set GODOT_47_EXE to the full path of the Godot 4.7 executable.
    popd
    pause
    exit /b 1
)
"%engine%" --path . %*
set "result=%errorlevel%"
popd
if not "%result%"=="0" pause
exit /b %result%
