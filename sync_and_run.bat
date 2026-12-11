@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul
cd /d "%~dp0"

echo ============================================
echo [1/4] 同步 GitHub ai-dev 分支...
echo ============================================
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
        git status -s
        pause
        exit /b 1
    )
)

git pull origin ai-dev
if errorlevel 1 (
    echo [错误] git pull 失败，请检查本地是否有冲突修改。
    git status -s
    pause
    exit /b 1
)

echo.
echo [同步完成] 当前最新提交：
git log -1 --oneline

:: 查找 Godot（优先 PATH，其次自动探测常见 Steam 安装路径）
:: 也可在下面手动指定路径，例如：set "GODOT_EXE=D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
if not defined GODOT_EXE (
    where godot >nul 2>nul && set "GODOT_EXE=godot"
)
if not defined GODOT_EXE (
    where godot4 >nul 2>nul && set "GODOT_EXE=godot4"
)
if not defined GODOT_EXE (
    for %%p in (
        "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
        "C:\Program Files\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
        "D:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
        "D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
        "E:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
        "F:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
    ) do (
        if not defined GODOT_EXE if exist %%p set "GODOT_EXE=%%~p"
    )
)
if not defined GODOT_EXE (
    echo.
    echo [提示] Git 代码与贴图已更新完毕！但未自动找到 Godot 可执行文件。
    echo        你可以直接切回 Steam 版 Godot 编辑器（若已打开，点"项目 - 重新加载当前项目"）运行，
    echo        或在 sync_and_run.bat 里手动设置 GODOT_EXE 路径。
    pause
    exit /b 0
)

echo.
echo [2/4] 导入 Godot 资源（使用：%GODOT_EXE%）...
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
