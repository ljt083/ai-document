# ai-me 同步脚本
# 用法：
#   .\sync.ps1              拉取更新（开机后跑一次）
#   .\sync.ps1 -Push "备注"  提交并推送所有改动
#   .\sync.ps1 -Status       只看状态，不动文件

param(
    [string]$Push,
    [switch]$Status
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

$repos = @(
    @{ Name = '公开仓'; Path = $root },
    @{ Name = '私有仓'; Path = (Join-Path $root 'private') }
)

function Invoke-Git {
    param([string]$Dir, [string[]]$GitArgs)
    $out = & git -C $Dir @GitArgs 2>&1
    return @{ Code = $LASTEXITCODE; Out = $out }
}

foreach ($r in $repos) {
    if (-not (Test-Path (Join-Path $r.Path '.git'))) {
        Write-Host "[跳过] $($r.Name)：尚未初始化 git 仓库" -ForegroundColor DarkGray
        continue
    }

    Write-Host "`n=== $($r.Name) ===" -ForegroundColor Cyan

    if ($Status) {
        & git -C $r.Path status --short --branch
        continue
    }

    # 1. 拉取（取不到 remote 时跳过）
    $remote = Invoke-Git -Dir $r.Path -GitArgs @('remote')
    $hasRemote = ($remote.Out -join ' ') -match 'origin'

    if ($hasRemote) {
        $pull = Invoke-Git -Dir $r.Path -GitArgs @('pull', '--rebase', '--autostash')
        if ($pull.Code -ne 0) {
            Write-Host "[警告] $($r.Name) 拉取失败，先手动解决冲突：" -ForegroundColor Yellow
            $pull.Out | ForEach-Object { Write-Host "  $_" }
        } else {
            Write-Host "拉取完成" -ForegroundColor Green
        }
    } else {
        Write-Host "未配置 remote，跳过拉取" -ForegroundColor DarkGray
    }

    # 2. 推送
    if ($Push) {
        & git -C $r.Path add -A
        $dirty = (& git -C $r.Path status --porcelain) -join ''
        if ([string]::IsNullOrWhiteSpace($dirty)) {
            Write-Host "无改动，跳过提交" -ForegroundColor DarkGray
            continue
        }
        & git -C $r.Path commit -m "$Push" | Out-Null
        if ($hasRemote) {
            & git -C $r.Path push
            if ($LASTEXITCODE -eq 0) {
                Write-Host "推送完成" -ForegroundColor Green
            } else {
                Write-Host "[失败] 推送报错，检查网络或凭据" -ForegroundColor Red
            }
        } else {
            Write-Host "已本地提交，但未配置 remote，没有推送" -ForegroundColor Yellow
        }
    }
}

Write-Host "`n完成。" -ForegroundColor Cyan
