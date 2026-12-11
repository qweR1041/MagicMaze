@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul
cd /d "%~dp0"

:: 如本机未把 godot 加入 PATH，可在这里手动填可执行文件路径，例如：
:: set "GODOT_EXE=D:\Tools\Godot_v4.8_win64.exe"
if not defined GODOT_EXE (
    where godot >nul 2>nul && set "GODOT_EXE=godot"
)
if not defined GODOT_EXE (
    where godot4 >nul 2>nul && set "GODOT_EXE=godot4"
)
if not defined GODOT_EXE (
    echo [错误] 未找到 godot 命令。请将 Godot 加入环境变量 PATH，或在脚本顶部设置 GODOT_EXE 路径。
    pause
    exit /b 1
)

echo [1/4] 同步 GitHub ai-dev 分支...
git fetch origin
if errorlevel 1 (
    echo [错误] git fetch 失败，请检查网络连接。
    pause
    exit /b 1
)

for /f "delims=" %%b in ('git rev-parse --abbrev-ref HEAD') do set "CUR_BRANCH=%%b"
if /i not "%CUR_BRANCH%"=="ai-dev" (
    git show-ref --verify --quiet refs/heads/ai-dev
    if errorlevel 1 (
        git checkout -b ai-dev origin/ai-dev
    ) else (
        git checkout ai-dev
    )
    if errorlevel 1 (
        echo [错误] 切换到 ai-dev 分支失败（可能有未提交的本地修改）。
        pause
        exit /b 1
    )
)

git pull origin ai-dev
if errorlevel 1 (
    echo [错误] git pull 失败，请检查本地是否有冲突修改。
    pause
    exit /b 1
)

echo.
echo [2/4] 导入 Godot 资源...
"%GODOT_EXE%" --headless --path mm2d --import
if errorlevel 1 (
    echo [错误] Godot --import 失败。
    pause
    exit /b 1
)

echo.
echo [3/4] 运行 Headless 冒烟测试...
"%GODOT_EXE%" --headless --path mm2d res://tools/smoke_test.tscn
if errorlevel 1 (
    echo.
    echo [失败] 冒烟测试未通过！请把上方 FAIL 输出发给 AI 修复。
    pause
    exit /b 1
)

echo.
echo [4/4] 冒烟测试全部通过，启动游戏...
set "GAME_ARGS=%*"
if "%GAME_ARGS%"=="" set "GAME_ARGS=--seed=2024"
"%GODOT_EXE%" --path mm2d -- %GAME_ARGS%
if errorlevel 1 (
    pause
    exit /b 1
)

endlocal
