# ============================================================
# 全书账本校验（对照 账本.json）
# 用法：
#   $code=[IO.File]::ReadAllText('check_ledger.ps1',[Text.Encoding]::UTF8)
#   & ([scriptblock]::Create($code))
# 退出码：0 全过；1 有 FAIL
# ============================================================

param(
    [string]$Root = 'D:\Novel\《我能看见宝贝》'
)

$ErrorActionPreference = 'Stop'
$ledgerPath = Join-Path $Root '工具\设定画布\账本.json'
$chapterDir = Join-Path $Root '章节'
$statePath = Join-Path $Root '章节\_状态追踪.md'

if (-not (Test-Path -LiteralPath $ledgerPath)) { Write-Output "[FAIL] 找不到账本：$ledgerPath"; exit 1 }
$ledger = Get-Content -LiteralPath $ledgerPath -Raw -Encoding UTF8 | ConvertFrom-Json

$chapters = Get-ChildItem -LiteralPath $chapterDir -File -Filter '第*.md' |
    Where-Object { $_.Name -match '^第(\d{3})章' } | Sort-Object Name

$fail = 0
$warn = 0

function Add-Fail([string]$msg) { Write-Output "[FAIL] $msg"; $global:fail++ }
function Add-Warn([string]$msg) { Write-Output "[WARN] $msg"; $global:warn++ }

# ---- 1) 禁用组合 ----
foreach ($ch in $chapters) {
    $num = [int]([regex]::Match($ch.Name, '第(\d{3})章').Groups[1].Value)
    $text = [System.IO.File]::ReadAllText($ch.FullName, [System.Text.Encoding]::UTF8)
    foreach ($rule in $ledger.禁用组合) {
        $range = $rule.章范围
        if ($range -and ($num -lt $range[0] -or $num -gt $range[1])) { continue }
        $m = [regex]::Matches($text, $rule.模式)
        if ($m.Count -gt 0) {
            Add-Fail ("第{0:000}章 命中禁用组合「{1}」×{2}：{3}" -f $num, $rule.模式, $m.Count, $rule.说明)
        }
    }
    foreach ($w in $ledger.钱账.禁用写法) {
        if ($text.Contains($w)) { Add-Fail ("第{0:000}章 出现禁用写法「{1}」" -f $num, $w) }
    }
}

# ---- 2) 钱账：周息/欠款 对照最近里程碑 ----
$ms = $ledger.钱账.里程碑 | Sort-Object 章
foreach ($ch in $chapters) {
    $num = [int]([regex]::Match($ch.Name, '第(\d{3})章').Groups[1].Value)
    $text = [System.IO.File]::ReadAllText($ch.FullName, [System.Text.Encoding]::UTF8)
    $m = $null
    foreach ($x in $ms) { if ($x.章 -le $num) { $m = $x } }
    if ($null -eq $m) { continue }

    $mm = [regex]::Match($text, '周息[^0-9]{0,8}(\d+)')
    if ($mm.Success) {
        $v = [int]$mm.Groups[1].Value
        if ($v -ne $m.周息) { Add-Fail ("第{0:000}章 周息 {1} 与账本（第{2}章起应为 {3}）不符" -f $num, $v, $m.章, $m.周息) }
    }
    $mm = [regex]::Match($text, '当前欠款[：:]\s*(\d+)')
    if ($mm.Success) {
        $v = [int]$mm.Groups[1].Value
        if ($v -ne $m.欠款) { Add-Fail ("第{0:000}章 欠款 {1} 与账本（第{2}章起应为 {3}）不符" -f $num, $v, $m.章, $m.欠款) }
    }
}

# ---- 3) 时间线：状态卡 055-100 单调 ----
if (Test-Path -LiteralPath $statePath) {
    $state = [System.IO.File]::ReadAllText($statePath, [System.Text.Encoding]::UTF8)
    $lo, $hi = $ledger.时间线.单调校验范围
    $days = @()
    foreach ($line in ($state -split '\r?\n')) {
        $m = [regex]::Match($line, '^\|\s*(\d{3})\s.*?第(\d+)(?:-(\d+))?天')
        if ($m.Success) {
            $n = [int]$m.Groups[1].Value
            $d = if ($m.Groups[3].Success) { [int]$m.Groups[3].Value } else { [int]$m.Groups[2].Value }
            if ($n -ge $lo -and $n -le $hi) { $days += [pscustomobject]@{ 章 = $n; 天 = $d } }
        }
    }
    $days = $days | Sort-Object 章
    for ($i = 1; $i -lt $days.Count; $i++) {
        if ($days[$i].天 -lt $days[$i - 1].天) {
            Add-Fail ("时间线回退：第{0:000}章 第{1}天 < 第{2:000}章 第{3}天" -f $days[$i].章, $days[$i].天, $days[$i - 1].章, $days[$i - 1].天)
        }
    }
    Write-Output ("时间线：校验 {0} 个章节锚点（第{1}-{2}章）" -f $days.Count, $lo, $hi)
}

# ---- 4) 编号：正文出现的编号必须在账本登记 ----
$known = @()
foreach ($x in $ledger.编号) { $known += $x.值 }
$known += @('零三七','零四三','零四五','零四六','零四八','零四九','零零一','零零三','零零四')
foreach ($ch in $chapters) {
    $num = [int]([regex]::Match($ch.Name, '第(\d{3})章').Groups[1].Value)
    $text = [System.IO.File]::ReadAllText($ch.FullName, [System.Text.Encoding]::UTF8)
    foreach ($m in [regex]::Matches($text, '零[零一二三四五六七八九]{2}')) {
        if ($known -notcontains $m.Value) {
            Add-Warn ("第{0:000}章 出现未登记编号「{1}」" -f $num, $m.Value)
        }
    }
}

Write-Output ''
Write-Output ("== 账本校验：{0} 章；FAIL={1}；WARN={2} ==" -f $chapters.Count, $fail, $warn)
if ($fail -gt 0) { exit 1 } else { exit 0 }
