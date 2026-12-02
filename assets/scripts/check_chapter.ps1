# ============================================================
# 章节机械自检脚本（阀门一）
# 用法（在 PowerShell 会话中直接调用，避免 .ps1 执行策略问题）：
#   $code = [System.IO.File]::ReadAllText('check_chapter.ps1', [Text.Encoding]::UTF8)
#   & ([scriptblock]::Create($code)) -Path '章节目录或单章文件'
# 退出码：0 = 全部 PASS；1 = 有 FAIL
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$Path
)

$ErrorActionPreference = 'Stop'

# ---- 规则配置（改这里即可扩展）----
$BannedWords = @('阉割', '旧客', '残魂', '夺舍', '死线', '重建世界', '以下为当时的建议')
$BannedPhrases = @('至于这局的怪强不强')
$TermFixes = @{ '灵活' = '敏捷' }   # 出现的词 -> 应写的词
# 已修复错误的回归检查（错误档案里的高频错误，写回去就报警）
$RegressionPatterns = @(
    @{ P = '背好背包'; N = '出门背背包：标准装进图才发' },
    @{ P = '五五五'; N = '分成数字含糊（应一次说清并复述）' },
    @{ P = '周利息三成'; N = '债务绕开官方生存贷款线' },
    @{ P = '一顿七毛五'; N = '低于物品最低价值 1 灵沙' },
    @{ P = '全部家当一百五十多'; N = '对陌生人报全副家当（违反忠告与人设）' },
    @{ P = '药单存了十年'; N = '与爷爷退休时间线冲突' },
    @{ P = '离周日还有六天'; N = '命金保护期自相矛盾' },
    @{ P = '至于这局的怪强不强'; N = '用户明令禁用的重复句' }
)
$MaxParagraph = 160                 # 超长段落阈值（字）
$MinChars = 2000                    # 每章最低字数
$ApostropheFail = 40                # ASCII 单引号数 > 此值 => FAIL（错误档案 #52）
$AnchorFromChapter = 101            # 关键数字锚点从第几章起强制校验
$ClicheRules = @(
    @{ W = '他忽然觉得'; N = 3 },
    @{ W = '不知道为什么'; N = 3 },
    @{ W = '沉默了一会儿'; N = 3 },
    @{ W = '像是'; N = 8 }
)

function Read-Utf8([string]$file) {
    return [System.IO.File]::ReadAllText($file, [System.Text.Encoding]::UTF8)
}

function Get-Chapters([string]$p) {
    if (Test-Path -LiteralPath $p -PathType Leaf) { return @(Get-Item -LiteralPath $p) }
    if (-not (Test-Path -LiteralPath $p -PathType Container)) { throw "路径不存在: $p" }
    return @(Get-ChildItem -LiteralPath $p -File -Filter '*.md' |
        Where-Object { $_.Name -match '^第\d{3}章' } |
        Sort-Object Name)
}

function Get-Anchors([string]$stateText) {
    $dt = @{}
    if ([string]::IsNullOrWhiteSpace($stateText)) { return $dt }
    $m = [regex]::Match($stateText, '##\s*关键数字锚点([\s\S]*?)(?=\r?\n##\s|\z)')
    if (-not $m.Success) { return $dt }
    foreach ($line in ($m.Groups[1].Value -split '\r?\n')) {
        $mm = [regex]::Match($line, '^\s*-\s*([^：:]+)[：:]\s*(.+?)\s*$')
        if ($mm.Success) {
            $k = $mm.Groups[1].Value.Trim()
            $v = $mm.Groups[2].Value.Trim()
            $dt[$k] = $v
        }
    }
    return $dt
}

function Test-AnchorValue($anchors, [string]$key, [string]$found, [string]$what) {
    if (-not $anchors.ContainsKey($key)) { return @() }
    $allowed = @($anchors[$key] -split '[|、,，]' | ForEach-Object { $_.Trim() })
    if ($allowed -notcontains $found) {
        return @("$what 数值 $found 与状态卡锚点「$key：$($anchors[$key])」不一致")
    }
    return @()
}

$failChapters = 0
$warnItems = 0
$chapters = Get-Chapters $Path
$folder = if (Test-Path -LiteralPath $Path -PathType Container) { (Resolve-Path -LiteralPath $Path).Path } else { Split-Path -Parent (Resolve-Path -LiteralPath $Path).Path }

# 状态卡与锚点（整目录检查时读一次）
$stateFile = Join-Path $folder '_状态追踪.md'
$stateText = if (Test-Path -LiteralPath $stateFile) { Read-Utf8 $stateFile } else { '' }
$anchors = Get-Anchors $stateText

foreach ($ch in $chapters) {
    $text = Read-Utf8 $ch.FullName
    $lines = $text -split '\r?\n'
    $issues = New-Object System.Collections.Generic.List[string]
    $warns = New-Object System.Collections.Generic.List[string]
    $numText = [regex]::Match($ch.Name, '第(\d{3})章').Groups[1].Value
    $num = if ($numText) { [int]$numText } else { 0 }

    # 1) 文件名
    if ($ch.Name -notmatch '^第\d{3}章 .+\.md$') {
        $issues.Add("文件名不符合 第XXX章 标题.md：$($ch.Name)")
    }

    # 2) 标题行
    $firstLine = ($lines | Where-Object { $_.Trim() -ne '' } | Select-Object -First 1)
    if ($firstLine -notmatch '^#\s') {
        $issues.Add("第一行不是 Markdown 标题")
    }
    elseif ($firstLine -notmatch '^#\s第\d{3}章\s') {
        $warns.Add("标题格式不统一（建议 第XXX章）：$firstLine")
    }

    # 3) 字数
    $plain = ($text -replace '[\s#*>\-|`]', '')
    $count = $plain.Length
    if ($count -lt $MinChars) {
        $issues.Add("字数不足：$count（<$MinChars）")
    }

    # 4) 禁用词 / 禁用句 / 术语统一
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        foreach ($w in $BannedWords) {
            if ($line.Contains($w)) { $issues.Add("禁用词「$w」于第 $($i + 1) 行") }
        }
        foreach ($ph in $BannedPhrases) {
            if ($line.Contains($ph)) { $issues.Add("禁用句「$ph」于第 $($i + 1) 行") }
        }
        foreach ($term in $TermFixes.Keys) {
            if ($line.Contains($term)) { $issues.Add("术语「$term」应写作「$($TermFixes[$term])」于第 $($i + 1) 行") }
        }
        foreach ($r in $RegressionPatterns) {
            if ($line.Contains($r.P)) { $issues.Add("回归错误「$($r.P)」于第 $($i + 1) 行：$($r.N)") }
        }
    }

    # 5) 超长段落（手机阅读要求短段）
    $blocks = $text -split '(?:\r?\n){2,}'
    $longCount = 0
    foreach ($b in $blocks) {
        $t = ($b -replace '\s', '').Trim()
        if ($t.Length -gt $MaxParagraph) { $longCount++ }
    }
    if ($longCount -gt 0) {
        $warns.Add("超长段落 $longCount 个（>$MaxParagraph 字，建议拆分）")
    }

    # 6) ASCII 单引号病（错误档案 #52）
    $apCount = ([regex]::Matches($text, "'")).Count
    if ($apCount -gt $ApostropheFail) {
        $issues.Add("ASCII 单引号 $apCount 个（>$ApostropheFail，单字引号病；正文只用中文双引号）")
    }
    elseif ($apCount -gt 0) {
        $warns.Add("ASCII 单引号 $apCount 个（建议改中文引号）")
    }

    # 7) 正文漏章节号（错误档案 #53）
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*#') { continue }
        if ($lines[$i] -match '第\d{1,3}章') {
            $issues.Add("正文出现章节号于第 $($i + 1) 行：$($lines[$i].Trim())")
        }
    }

    # 8) 口头禅 / 重复句（WARN）
    foreach ($c in $ClicheRules) {
        $cnt = ([regex]::Matches($text, [regex]::Escape($c.W))).Count
        if ($cnt -ge $c.N) { $warns.Add("口头禅「$($c.W)」出现 $cnt 次（阈值 $($c.N)）") }
    }
    $sents = $text -split '[。！？!?]' | ForEach-Object { ($_ -replace '[\s——]', '').Trim() } |
        Where-Object { $_.Length -ge 10 }
    $dups = $sents | Group-Object | Where-Object { $_.Count -ge 2 } | Sort-Object Count -Descending | Select-Object -First 3
    foreach ($d in $dups) {
        $warns.Add("重复句 ×$($d.Count)：$($d.Name.Substring(0,[Math]::Min(24,$d.Name.Length)))…")
    }

    # 8) 关键数字锚点（第 101 章起强制）
    if ($num -ge $AnchorFromChapter) {
        foreach ($p in @(
            @{ Re = '当前体质[：:]\s*(\d+)'; Key = '体质'; What = '当前体质' },
            @{ Re = '周息[^0-9]{0,8}(\d+)'; Key = '周息'; What = '周息' },
            @{ Re = '总欠[^0-9]{0,8}([\d.]+)\s*万'; Key = '债务'; What = '总欠' }
        )) {
            $mm = [regex]::Match($text, $p.Re)
            if ($mm.Success) {
                foreach ($e in (Test-AnchorValue $anchors $p.Key $mm.Groups[1].Value $p.What)) { $issues.Add($e) }
            }
        }
    }

    # 9) 输出单章结果
    $status = if ($issues.Count -gt 0) { 'FAIL' } else { 'PASS' }
    Write-Output ''
    Write-Output "== $($ch.Name) =="
    Write-Output "   字数: $count   状态: $status"
    if ($issues.Count -gt 0) {
        foreach ($x in $issues) { Write-Output "   [FAIL] $x" }
        $failChapters++
    }
    if ($warns.Count -gt 0) {
        foreach ($x in $warns) { Write-Output "   [WARN] $x"; $warnItems++ }
    }
}

# 10) 状态追踪卡完整性（阀门二的自动部分）
if (Test-Path -LiteralPath $stateFile) {
    foreach ($ch in $chapters) {
        $m = [regex]::Match($ch.Name, '第(\d{3})章')
        if ($m.Success) {
            $num = $m.Groups[1].Value
            $found = ($stateText -match "第\s*$num\s*章") -or ($stateText -match "\|\s*$num\s")
            if (-not $found) {
                Write-Output "   [WARN] 状态追踪卡缺少 第${num}章 条目"
                $warnItems++
            }
        }
    }
} else {
    Write-Output "   [WARN] 未找到 _状态追踪.md，阀门二（承前自洽）无法自动核对"
    $warnItems++
}

if ($anchors.Count -eq 0) {
    Write-Output "   [WARN] 状态卡缺少「## 关键数字锚点」，阀门六数字对账降级为人工"
    $warnItems++
}

Write-Output ''
Write-Output "== 汇总：$($chapters.Count) 章；FAIL=$failChapters 章；WARN=$warnItems 项 =="
if ($failChapters -gt 0) { exit 1 } else { exit 0 }
