# ============================================================
# 阀门十：补圆闭环校验
# 规则：补圆台账里 状态=已补 的每一条，必须同时满足：
#   ① 补圆章文件存在
#   ② 该章状态卡行含"补圆"
#   ③ 设定变更记录里含"补圆"
#   ④ 已发布欠账与补圆计划里能查到该已发布章
# 退出码：0 全过；1 有缺项
# ============================================================

param(
    [string]$Root = 'D:\Novel\《我能看见宝贝》'
)

$ErrorActionPreference = 'Stop'
$ledgerPath = Join-Path $Root '工具\章节审查\补圆台账.md'
$statePath = Join-Path $Root '章节\_状态追踪.md'
$changePath = Join-Path $Root '工具\设定画布\设定变更记录.md'
$planPath = Join-Path $Root '工具\章节审查\已发布欠账与补圆计划.md'
$chapterDir = Join-Path $Root '章节'

foreach ($p in @($ledgerPath, $statePath, $changePath, $planPath)) {
    if (-not (Test-Path -LiteralPath $p)) { Write-Output "[FAIL] 缺文件：$p"; exit 1 }
}

$ledger = [System.IO.File]::ReadAllText($ledgerPath, [System.Text.Encoding]::UTF8)
$state = [System.IO.File]::ReadAllText($statePath, [System.Text.Encoding]::UTF8)
$change = [System.IO.File]::ReadAllText($changePath, [System.Text.Encoding]::UTF8)
$plan = [System.IO.File]::ReadAllText($planPath, [System.Text.Encoding]::UTF8)

$fail = 0
$done = 0

foreach ($line in ($ledger -split '\r?\n')) {
    if ($line -notmatch '^\|\s*B\d{2}\s*\|') { continue }
    $cols = ($line -split '\|') | ForEach-Object { $_.Trim() }
    # cols: '', ID, 已发布章, 问题, 补圆章, 账本影响, 状态, ''
    if ($cols.Count -lt 7) { continue }
    $id = $cols[1]; $pub = $cols[2]; $back = $cols[4]; $status = $cols[6]
    if ($status -ne '已补') { continue }
    $done++
    $backNum = [regex]::Match($back, '\d{3}').Value
    if (-not $backNum) { Write-Output "[FAIL] $id 补圆章格式不正确：$back"; $fail++; continue }

    $chFile = Get-ChildItem -LiteralPath $chapterDir -File -Filter ("第{0}章*.md" -f $backNum) | Select-Object -First 1
    if (-not $chFile) { Write-Output "[FAIL] $id 补圆章不存在：第$backNum 章"; $fail++; continue }

    if ($state -notmatch "\|\s*$backNum\s[^\n]*补圆") {
        Write-Output "[FAIL] $id 状态卡第${backNum}章行缺'补圆'标记"
        $fail++
    }
    if ($change -notmatch '补圆') {
        Write-Output "[FAIL] $id 设定变更记录缺'补圆'记录"
        $fail++
    }
    $pubNum = [regex]::Match($pub, '\d{3}').Value
    if ($pubNum -and $plan -notmatch $pubNum) {
        Write-Output "[FAIL] $id 补圆计划中查不到已发布章 $pub"
        $fail++
    }
}

Write-Output ("== 补圆闭环：已补 {0} 条；缺项 {1} 项 ==" -f $done, $fail)
if ($fail -gt 0) { exit 1 } else { exit 0 }
