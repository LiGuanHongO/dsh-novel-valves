# ============================================================
# 已发布章节锁定校验（阀门九）
# 规则：001-009 已上传，任何改动（含错别字、标点、重写）一律 FAIL。
# 用法：& ([scriptblock]::Create([IO.File]::ReadAllText('check_locked.ps1',[Text.Encoding]::UTF8)))
# 退出码：0 未改动；1 有改动或缺失
# ============================================================

param(
    [string]$Root = 'D:\Novel\《我能看见宝贝》'
)

$ErrorActionPreference = 'Stop'
$lockPath = Join-Path $Root '工具\章节审查\已发布章节锁.json'
$chapterDir = Join-Path $Root '章节'

if (-not (Test-Path -LiteralPath $lockPath)) {
    Write-Output "[FAIL] 找不到锁定清单：$lockPath"
    exit 1
}

$lock = Get-Content -LiteralPath $lockPath -Raw -Encoding UTF8 | ConvertFrom-Json
$fail = 0

foreach ($item in $lock.章节) {
    $path = Join-Path $chapterDir $item.文件
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Output "[FAIL] 已发布章节缺失：$($item.章)"
        $fail++
        continue
    }
    $h = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    if ($h -ne $item.SHA256) {
        Write-Output "[FAIL] 已发布章节被改动：$($item.章)（当前 $($h.Substring(0,12))…／基线 $($item.SHA256.Substring(0,12))…）"
        $fail++
    }
}

Write-Output ''
Write-Output ("== 已发布章节锁定：检查 {0} 章；被改动/缺失 {1} 章 ==" -f $lock.章节.Count, $fail)
if ($fail -gt 0) { exit 1 } else { exit 0 }
