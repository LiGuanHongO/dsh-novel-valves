# ============================================================
# 交付检查（阀门七总闸）：一条命令跑完交付前置检查
# 用法：
#   $code = [IO.File]::ReadAllText('交付检查.ps1',[Text.Encoding]::UTF8)
#   & ([scriptblock]::Create($code))
# 检查项：
#   1 阀门一 机械检查（字数/禁用词/术语/回归/状态卡）
#   2 阀门七 画布缺失检查（依赖图第三表是否含全部章节）
#   3 画布文件齐全（状态卡/依赖图/变更记录）
#   4 最新章审核报告已存档
#   5 状态卡含最新章
# 退出码：0 全过；1 有 FAIL
# ============================================================

param([string]$Root)
if (-not $Root) { $Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }

$ErrorActionPreference = 'Stop'
$global:fail = 0

function Report([string]$name, [bool]$ok, [string]$detail) {
    if ($ok) { Write-Output "[PASS] $name  $detail" }
    else { Write-Output "[FAIL] $name  $detail"; $global:fail++ }
}

Write-Output '==== 交付检查 ===='

# 1) 阀门一 机械检查（复制一份带 BOM 的临时脚本再跑，避免中文被按 ANSI 解析）
$checkScript = Join-Path $Root '工具\章节审查\check_chapter.ps1'
$checkTmp = Join-Path $env:TEMP ('check_chapter_' + [guid]::NewGuid().ToString('N') + '.ps1')
$checkText = [System.IO.File]::ReadAllText($checkScript, [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText($checkTmp, $checkText, (New-Object System.Text.UTF8Encoding($true)))
$checkOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $checkTmp -Path (Join-Path $Root '章节') 2>&1
$checkCode = $LASTEXITCODE
Remove-Item -LiteralPath $checkTmp -Force -ErrorAction SilentlyContinue
Report '阀门一 机械检查' ($checkCode -eq 0) ("退出码=$checkCode")

# 1.5) 阀门八 账本校验（对照 账本.json）
$ledgerScript = Join-Path $Root '工具\章节审查\check_ledger.ps1'
$ledgerTmp = Join-Path $env:TEMP ('check_ledger_' + [guid]::NewGuid().ToString('N') + '.ps1')
$ledgerText = [System.IO.File]::ReadAllText($ledgerScript, [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText($ledgerTmp, $ledgerText, (New-Object System.Text.UTF8Encoding($true)))
$ledgerOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $ledgerTmp 2>&1
$ledgerCode = $LASTEXITCODE
Remove-Item -LiteralPath $ledgerTmp -Force -ErrorAction SilentlyContinue
Report '阀门八 账本校验' ($ledgerCode -eq 0) ("退出码=$ledgerCode")

# 1.8) 阀门九 已发布章节锁定（001-009 哈希基线）
$lockScript = Join-Path $Root '工具\章节审查\check_locked.ps1'
$lockTmp = Join-Path $env:TEMP ('check_locked_' + [guid]::NewGuid().ToString('N') + '.ps1')
$lockText = [System.IO.File]::ReadAllText($lockScript, [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText($lockTmp, $lockText, (New-Object System.Text.UTF8Encoding($true)))
$lockOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $lockTmp 2>&1
$lockCode = $LASTEXITCODE
Remove-Item -LiteralPath $lockTmp -Force -ErrorAction SilentlyContinue
Report '阀门九 已发布章节锁定' ($lockCode -eq 0) ("退出码=$lockCode")

# 1.9) 阀门十 补圆闭环（已发布章的问题必须在后续章登记并补齐四件套）
$backfillScript = Join-Path $Root '工具\章节审查\check_backfill.ps1'
$backfillTmp = Join-Path $env:TEMP ('check_backfill_' + [guid]::NewGuid().ToString('N') + '.ps1')
$backfillText = [System.IO.File]::ReadAllText($backfillScript, [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText($backfillTmp, $backfillText, (New-Object System.Text.UTF8Encoding($true)))
$backfillOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $backfillTmp 2>&1
$backfillCode = $LASTEXITCODE
Remove-Item -LiteralPath $backfillTmp -Force -ErrorAction SilentlyContinue
Report '阀门十 补圆闭环' ($backfillCode -eq 0) ("退出码=$backfillCode")

# 2) 阀门七 画布缺失检查
$canvasScript = Join-Path $Root '工具\设定画布\重建画布.ps1'
$canvasOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $canvasScript 2>&1
$canvasCode = $LASTEXITCODE
Report '阀门七 画布缺失检查' ($canvasCode -eq 0) ("退出码=$canvasCode")

# 3) 画布文件齐全
foreach ($rel in @('章节\_状态追踪.md', '工具\设定画布\设定依赖图.md', '工具\设定画布\设定变更记录.md')) {
    $p = Join-Path $Root $rel
    Report "画布文件: $rel" (Test-Path -LiteralPath $p) ''
}

# 4) 最新章审核报告
$chapters = Get-ChildItem -LiteralPath (Join-Path $Root '章节') -Filter '第*.md' -File | Sort-Object Name
if ($chapters.Count -gt 0) {
    $latest = $chapters | Select-Object -Last 1
    $num = ''
    if ($latest.Name -match '第(\d{3})章') { $num = $matches[1] }
    $reportPath = Join-Path $Root "审核\第${num}章 审核报告.md"
    Report "审核报告存档（第${num}章）" (Test-Path -LiteralPath $reportPath) $reportPath

    # 5) 状态卡含最新章
    $statePath = Join-Path $Root '章节\_状态追踪.md'
    if (Test-Path -LiteralPath $statePath) {
        $stateText = [System.IO.File]::ReadAllText($statePath, [System.Text.Encoding]::UTF8)
        $hasState = ($stateText -match "\|\s*$num\s")
        Report "状态卡含最新章（第${num}章）" $hasState ''
    }
} else {
    Report '章节文件' $false '未找到章节'
}

Write-Output ''
if ($global:fail -eq 0) { Write-Output '== 交付检查：全部通过 =='; exit 0 }
else { Write-Output "== 交付检查：$($global:fail) 项未通过 =="; exit 1 }
