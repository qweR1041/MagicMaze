param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$GameArgs
)

$ErrorActionPreference = "Stop"
Set-Location -LiteralPath $PSScriptRoot

function Wait-AndExit([int]$Code) {
    Write-Host ""
    Read-Host "按回车键关闭窗口" | Out-Null
    exit $Code
}

Write-Host "============================================"
Write-Host "[1/4] 同步 GitHub ai-dev 分支..."
Write-Host "============================================"

git fetch origin
if ($LASTEXITCODE -ne 0) {
    Write-Host "[错误] git fetch 失败，请检查网络连接。" -ForegroundColor Red
    Wait-AndExit 1
}

$curBranch = (git rev-parse --abbrev-ref HEAD).Trim()
if ($curBranch -ne "ai-dev") {
    git show-ref --verify --quiet refs/heads/ai-dev
    if ($LASTEXITCODE -ne 0) {
        git checkout -b ai-dev origin/ai-dev
    } else {
        git checkout ai-dev
    }
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[错误] 切换到 ai-dev 分支失败（可能有未提交的本地修改）。" -ForegroundColor Red
        git status -s
        Wait-AndExit 1
    }
}

git pull origin ai-dev
if ($LASTEXITCODE -ne 0) {
    Write-Host "[错误] git pull 失败，请检查本地是否有冲突修改。" -ForegroundColor Red
    git status -s
    Wait-AndExit 1
}

Write-Host ""
Write-Host "[同步完成] 当前最新提交：" -ForegroundColor Green
git log -1 --oneline

# 查找 Godot（优先环境变量 GODOT_EXE -> PATH -> 常见 Steam 安装路径）
$godotExe = $env:GODOT_EXE
if (-not $godotExe) {
    foreach ($cmdName in @("godot", "godot4")) {
        $cmd = Get-Command $cmdName -ErrorAction SilentlyContinue
        if ($cmd) {
            $godotExe = $cmd.Source
            break
        }
    }
}
if (-not $godotExe) {
    $candidates = @(
        "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe",
        "C:\Program Files\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe",
        "D:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe",
        "D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe",
        "E:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe",
        "F:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
    )
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) {
            $godotExe = $p
            break
        }
    }
}

if (-not $godotExe) {
    Write-Host ""
    Write-Host "[提示] Git 代码与贴图已更新完毕！但未自动找到 Godot 可执行文件。" -ForegroundColor Yellow
    Write-Host "       可直接切回 Steam 版 Godot 编辑器（点 '项目 -> 重新加载当前项目'）运行，"
    Write-Host "       或在环境变量里设置 GODOT_EXE 指向你的 Godot 路径。"
    Wait-AndExit 0
}

Write-Host ""
Write-Host "[2/4] 导入 Godot 资源（$godotExe）..."
& $godotExe --headless --path mm2d --import
if ($LASTEXITCODE -ne 0) {
    Write-Host "[错误] Godot --import 失败。" -ForegroundColor Red
    Wait-AndExit 1
}

Write-Host ""
Write-Host "[3/4] 运行 Headless 冒烟测试..."
& $godotExe --headless --path mm2d res://tools/smoke_test.tscn
if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "[失败] 冒烟测试未通过！请把上方 FAIL 输出发给 AI 修复。" -ForegroundColor Red
    Wait-AndExit 1
}

Write-Host ""
Write-Host "[4/4] 冒烟测试全部通过，启动游戏..." -ForegroundColor Green
if (-not $GameArgs -or $GameArgs.Count -eq 0) {
    $GameArgs = @("--seed=2024")
}
& $godotExe --path mm2d -- @GameArgs
if ($LASTEXITCODE -ne 0) {
    Wait-AndExit 1
}
