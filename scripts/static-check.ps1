[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot "Common.ps1")

$repoRoot = Split-Path -Parent $PSScriptRoot
$mainPath = Join-Path $repoRoot "src\ClipOCR-Pro.ahk"
# Normalize once so every anchored regex below is line-ending agnostic (editors may save CRLF).
$main = (Get-Content -Raw -LiteralPath $mainPath) -replace "`r`n", "`n"
$failures = [Collections.Generic.List[string]]::new()

function Assert-Project {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) {
        $script:failures.Add($Message)
    }
}

foreach ($scriptPath in @(
    (Join-Path $PSScriptRoot "Common.ps1"),
    (Join-Path $PSScriptRoot "ReleaseSafety.ps1"),
    (Join-Path $PSScriptRoot "release.ps1"),
    (Join-Path $PSScriptRoot "sign_release.ps1"),
    (Join-Path $PSScriptRoot "sign-inno-component.ps1"),
    (Join-Path $PSScriptRoot "normalize-eol.ps1"),
    (Join-Path $PSScriptRoot "build.ps1"),
    (Join-Path $PSScriptRoot "publish.ps1"),
    (Join-Path $PSScriptRoot "Invoke-WindowsOcr.ps1"),
    (Join-Path $PSScriptRoot "Prepare-RapidOcrRuntime.ps1"),
    $PSCommandPath
)) {
    $tokens = $null
    $parseErrors = $null
    $null = [Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
    Assert-Project ($parseErrors.Count -eq 0) "PowerShell syntax errors in $scriptPath"
}

# Line endings are pinned by .gitattributes so CI and local builds hash identically; the policy
# must exist and the checked-out tree must actually be normalized (older clones may still hold CRLF).
$gitAttributesPath = Join-Path $repoRoot ".gitattributes"
$gitAttributes = if (Test-Path -LiteralPath $gitAttributesPath -PathType Leaf) { Get-Content -Raw -LiteralPath $gitAttributesPath } else { "" }
Assert-Project ($gitAttributes -match '(?m)^\*\s+text=auto\s+eol=lf') ".gitattributes must exist and pin '* text=auto eol=lf'."
# Only an exported source archive has no .git entry (clones, worktrees and submodules all do); every
# other git failure, such as dubious ownership, must fail the check rather than skip it.
if (Test-Path -LiteralPath (Join-Path $repoRoot ".git")) {
    # scripts/normalize-eol.ps1 owns the repair; both scripts share the parser in Common.ps1.
    try {
        $unnormalized = @(Get-UnnormalizedTextEolEntries $repoRoot | ForEach-Object { $_.Path })
        Assert-Project ($unnormalized.Count -eq 0) "Tracked text files are not LF-normalized; run scripts/normalize-eol.ps1: $($unnormalized -join ', ')"
    } catch {
        Assert-Project $false "Could not verify line endings: $($_.Exception.Message)"
    }
} else {
    Write-Host "Line-ending check skipped: no .git entry (exported source archives are LF by construction)."
}

$appVersionValue = $null
$fileVersionValue = $null
try {
    $appVersionValue = Get-AppVersion -SourceText $main
} catch {
    $appVersionValue = $null
}
try {
    $fileVersionValue = Get-Ahk2ExeFileVersion -SourceText $main
} catch {
    $fileVersionValue = $null
}
Assert-Project ($null -ne $appVersionValue) "APP_VERSION is missing."
Assert-Project ($null -ne $fileVersionValue) "Ahk2Exe file version is missing."
if ($null -ne $appVersionValue -and $null -ne $fileVersionValue) {
    Assert-Project ($fileVersionValue -eq "$appVersionValue.0") "App and file versions differ."
}

foreach ($include in @(
    "SuiteRegistry.ahk",
    "OcrService.ahk",
    "HealthCheck.ahk",
    "SettingsManager.ahk",
    "ClipboardSafety.ahk",
    "AnnotationTools.ahk",
    "TranslateService.ahk",
    "DashboardDialog.ahk",
    "ManualTexts.ahk"
)) {
    Assert-Project ($main -match "(?m)^#Include $([regex]::Escape($include))$") "Missing module include: $include"
    Assert-Project (Test-Path -LiteralPath (Join-Path $repoRoot "src\$include") -PathType Leaf) "Missing module file: src\$include"
}

# A single & in a menu label is an accelerator marker and disappears on screen; it must be written as &&.
foreach ($menuLabel in [regex]::Matches($main, '(?m)^\s*(?:Tray|\w*Menu)\.Add\([^"\r\n]*"([^"]*)"')) {
    Assert-Project ($menuLabel.Groups[1].Value.Replace('&&', '') -notmatch '&') "Menu label hides its '&' (write '&&'): $($menuLabel.Groups[1].Value)"
}

foreach ($fnOnlyModule in @(
    "ClipboardSafety.ahk",
    "AnnotationTools.ahk",
    "TranslateService.ahk",
    "DashboardDialog.ahk",
    "ManualTexts.ahk"
)) {
    $modPath = Join-Path $repoRoot "src\$fnOnlyModule"
    if (Test-Path -LiteralPath $modPath -PathType Leaf) {
        $modRaw = (Get-Content -Raw -LiteralPath $modPath) -replace "`r`n", "`n"
        Assert-Project ($modRaw -notmatch '\bFileInstall\b') "$fnOnlyModule must not contain FileInstall directives."
        Assert-Project ($modRaw -notmatch '(?m)^#') "$fnOnlyModule must not contain top-level # directives."
        Assert-Project ($modRaw -notmatch '(?m)^global\s') "$fnOnlyModule must not contain top-level global declarations."
        Assert-Project ($modRaw -notmatch '(?m)^[^\s;].*::') "$fnOnlyModule must not contain top-level hotkey definitions."
        $inBlockComment = $false
        $inContinuation = $false
        foreach ($rawLine in ($modRaw -split "`n")) {
            $trimmed = $rawLine.Trim()
            if ($inBlockComment) {
                if ($trimmed -match '^\*/') { $inBlockComment = $false }
                continue
            }
            if ($trimmed -match '^/\*') { $inBlockComment = $true; continue }
            if ($inContinuation) {
                if ($trimmed -match '^\)') { $inContinuation = $false }
                continue
            }
            if ($trimmed -match '^\((?:\s*(?:Join|LTrim|RTrim0|Comments|`|%|,)[^)]*)?$' -and $trimmed -notmatch '\)$') {
                $inContinuation = $true
                continue
            }
            if ($rawLine -eq '' -or $rawLine -match '^[\s;]' -or $rawLine -match '^[A-Za-z_][A-Za-z0-9_]*\s*\(' -or $rawLine -match '^\}\s*(?:;.*)?$') {
                continue
            }
            Assert-Project $false "$fnOnlyModule contains unexpected top-level line outside functions: $rawLine"
            break
        }
    }
}

$menuNumbers = @([regex]::Matches($main, '(?m)^ClipMenu\.Add\("[^"]*? (\d+)\.') |
    ForEach-Object { [int]$_.Groups[1].Value })
Assert-Project ($menuNumbers.Count -eq 20) "Expected 20 numbered capture-menu commands."
for ($index = 0; $index -lt $menuNumbers.Count; $index++) {
    Assert-Project ($menuNumbers[$index] -eq ($index + 1)) "Capture-menu numbering is out of sequence."
}

function Get-DirectMsgBoxCallCount {
    param([string]$SourceText)
    $norm = $SourceText -replace "`r`n", "`n"
    # Strip block comments, line comments, and quoted strings so literals/comments never cause false matches or bypasses.
    $stripped = [regex]::Replace($norm, '(?s)/\*.*?\*/', ' ')
    $stripped = [regex]::Replace($stripped, '"(?:[^`"\n]|`.)*"|''(?:[^`''\n]|`.)*''', '""')
    $stripped = [regex]::Replace($stripped, '(?m)(?:^|[ \t]);.*$', '')
    return [regex]::Matches($stripped, '(?i)(?<![A-Za-z0-9_.])MsgBox(?:\s*\(|\s+[^=\r\n])').Count
}

# Self-test the MsgBox guard against conditional, lowercase, multiline, string, and comment edge cases.
Assert-Project ((Get-DirectMsgBoxCallCount 'if MsgBox("hi")') -eq 1) "MsgBox guard must catch conditional MsgBox calls."
Assert-Project ((Get-DirectMsgBoxCallCount 'msgbox("hi 0x40000")') -eq 1) "MsgBox guard must catch lowercase calls and ignore string flags."
Assert-Project ((Get-DirectMsgBoxCallCount "MsgBox(`n  `"line1`",`n  `"title`",`n  `"0x40000`")") -eq 1) "MsgBox guard must catch multiline MsgBox calls."
Assert-Project ((Get-DirectMsgBoxCallCount 'ShowTopmostMsgBox("hi") ; MsgBox("comment")') -eq 0) "MsgBox guard must allow ShowTopmostMsgBox and comments."

$ahkSources = Get-ChildItem -LiteralPath (Join-Path $repoRoot "src") -Filter "*.ahk" -File |
    Where-Object { $_.Name -ne "Gdip_All.ahk" } |
    Sort-Object Name
Assert-Project ($ahkSources.Count -gt 0) "Expected project .ahk source files under src/."
foreach ($sourceFile in $ahkSources) {
    $moduleText = Get-Content -Raw -LiteralPath $sourceFile.FullName
    Assert-Project ($moduleText -notmatch '\bRegWrite\b') "$($sourceFile.Name) must not write Registry values."
    if ($sourceFile.Name -ne "HealthCheck.ahk") {
        $directMsgBoxes = Get-DirectMsgBoxCallCount $moduleText
        if ($sourceFile.Name -eq "ClipOCR-Pro.ahk") {
            # Only 3 sanctioned direct MsgBox calls exist: GDI+ startup failure, migration failure, and ShowTopmostMsgBox.
            Assert-Project ($directMsgBoxes -eq 3) "ClipOCR-Pro.ahk must have exactly 3 direct MsgBox calls (startup failures + ShowTopmostMsgBox), found $directMsgBoxes."
            Assert-Project ($moduleText -match 'return\s+MsgBox\(text,\s*title,\s*BuildTopmostMsgBoxOptions\(options,\s*ownerHwnd\)\)') "ShowTopmostMsgBox must delegate to BuildTopmostMsgBoxOptions."
            Assert-Project ($moduleText -match 'MsgBox\("GDI\+ failed to start\.",\s*APP_NAME,\s*"Iconx 0x40000"\)') "GDI+ startup MsgBox must remain topmost (0x40000)."
            Assert-Project ($moduleText -match 'MsgBox\("Settings migration could not be completed\.[^"\r\n]*"\s+err\.Message,\s*"Settings Migration Failed",\s*262160\)') "Settings migration MsgBox must remain topmost (262160)."
        } else {
            Assert-Project ($directMsgBoxes -eq 0) "$($sourceFile.Name) must use ShowTopmostMsgBox instead of direct MsgBox ($directMsgBoxes found)."
        }
    }
}

$ocrText = Get-Content -Raw -LiteralPath (Join-Path $repoRoot "src\OcrService.ahk")
$ocrHelperText = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot "Invoke-WindowsOcr.ps1")
$rapidOcrHelperPath = Join-Path $PSScriptRoot "Invoke-RapidOcr.py"
Assert-Project ($ocrText -notmatch 'https?://|GoogleTranslate|EnsureTranslationConsent') "Local OCR service crosses the external-service boundary."
Assert-Project ($ocrHelperText -notmatch 'Invoke-WebRequest|HttpClient|WebClient|https?://') "Windows OCR helper contains network access."
Assert-Project (Test-Path -LiteralPath $rapidOcrHelperPath -PathType Leaf) "RapidOCR helper is missing."
if (Test-Path -LiteralPath $rapidOcrHelperPath -PathType Leaf) {
    $rapidOcrHelperText = Get-Content -Raw -LiteralPath $rapidOcrHelperPath
    Assert-Project ($rapidOcrHelperText -notmatch 'https?://|\burllib\b|\brequests\b|\bhttp\.client\b|\bsocket\b|download_file|DownloadFile') "RapidOCR helper contains network access."
    Assert-Project ($rapidOcrHelperText -match 'APPROVED_MODEL_SHA256' -and $rapidOcrHelperText -match 'custom_metadata_map' -and $rapidOcrHelperText -match 'REQUIRED_RAPIDOCR_VERSION' -and $rapidOcrHelperText -match 'REQUIRED_ONNXRUNTIME_VERSION') "RapidOCR helper must verify model checksums, runtime versions, and embedded dictionary metadata."
}
Assert-Project ($main -match 'FileInstall\("\.\.\\scripts\\Invoke-WindowsOcr\.ps1"') "Compiled OCR helper embedding is missing."
Assert-Project ($main -match 'FileInstall\("\.\.\\scripts\\Invoke-RapidOcr\.py"') "Compiled RapidOCR helper embedding is missing."

# Matches an invocation of $Executable with $Verb in every form the scripts use: a bare command
# (`git push`, `& git -C $root push`) or an argument array (`Invoke-Native git @("push", ...)`,
# `git ($base + @("-C", $root, "push"))`). The executable must sit where a command can start (line
# start, after an operator, or as the tool passed to Invoke-Native), so prose in strings or comments
# such as "commit them" never matches.
function Get-NativeCallPattern {
    param([string]$Executable, [string]$Verb)

    $token = '(?:^|[=(&|;{]|Invoke-Native(?:Checked)?)\s*' + $Executable + '(?:\.exe)?'
    $bare = '(?:\s+[^\s"''()@;|&#]+)*?\s+' + $Verb + '(?![\w-])'
    $array = '\s+\(?\s*(?:\$\w+\s*\+\s*)?@\(\s*(?:(?:"[^"]*"|''[^'']*''|\$[\w.]+)\s*,\s*)*?["'']' + $Verb + '["'']'
    return "(?im)$token(?:$bare|$array)"
}

$buildText = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot "build.ps1")
$publishText = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot "publish.ps1")
$setupIssText = Get-Content -Raw -LiteralPath (Join-Path $repoRoot "installer\setup.iss")
Assert-Project ($buildText -notmatch (Get-NativeCallPattern 'git' 'push')) "Build script must not push."
Assert-Project ($buildText -notmatch '(?im)(?:^|[=(&|;{]|Invoke-Native(?:Checked)?)\s*gh(?:\.exe)?(?:\s|$)') "Build script must not invoke gh."
Assert-Project ($buildText -notmatch 'CLIPOCR_RAPIDOCR_DIR|Prepare-RapidOcrRuntime') "Build script must not reference CLIPOCR_RAPIDOCR_DIR or Prepare-RapidOcrRuntime."
Assert-Project ($setupIssText -notmatch 'dist[/\\]ocr|DestDir:\s*"\{app\}\\ocr"') "Light installer script must not sweep dist\ocr into {app}\ocr."
$setupIssNoComments = ($setupIssText -replace "`r`n", "`n" -split "`n" | Where-Object { $_ -notmatch '^\s*;' }) -join "`n"
$setupSectionMatch = [regex]::Match($setupIssNoComments, '(?ms)^\s*\[Setup\]\s*$(.*?)(?=^\s*\[|\z)')
$signBlockMatch = if ($setupSectionMatch.Success) { [regex]::Match($setupSectionMatch.Groups[1].Value, '(?ms)^\s*#ifdef\s+SignRelease\s*$(.*?)^\s*#endif\s*$') } else { $null }
$signBlockBody = if ($null -ne $signBlockMatch -and $signBlockMatch.Success) { $signBlockMatch.Groups[1].Value } else { "" }
Assert-Project ($signBlockBody -ne "" -and $signBlockBody -notmatch '(?m)^\s*#(?:if|ifdef|ifndef|else|elif)\b' -and $signBlockBody -match '(?m)^\s*SignTool\s*=\s*ClipOcrSign\s*$' -and $signBlockBody -match '(?m)^\s*SignedUninstaller\s*=\s*yes\s*$' -and $signBlockBody -match '(?m)^\s*SignedUninstallerDir\s*=\s*\{#MySignedUninstallerDir\}\s*$') "installer/setup.iss [Setup] must configure SignTool=ClipOcrSign, SignedUninstaller=yes, and SignedUninstallerDir={#MySignedUninstallerDir} directly inside an active #ifdef SignRelease block."
Assert-Project (Test-Path -LiteralPath (Join-Path $PSScriptRoot "sign-inno-component.ps1") -PathType Leaf) "Inno Setup signing helper scripts/sign-inno-component.ps1 is missing."
$buildAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot "build.ps1"), [ref]$null, [ref]$null)
$signIfBranch = $buildAst.Find({ param($n) $n -is [Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -eq '$signInnoComponents' }, $true)
$signBranchBlock = if ($null -ne $signIfBranch) { $signIfBranch.Clauses[0].Item2 } else { $null }
$signIsccArgsAssign = if ($null -ne $signBranchBlock) { $signBranchBlock.Find({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$isccArgs' }, $true) } else { $null }
$signIsccCall = if ($null -ne $signBranchBlock) { $signBranchBlock.Find({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.CommandElements.Count -ge 3 -and $n.CommandElements[0].Extent.Text -eq 'Invoke-NativeChecked' -and $n.CommandElements[1].Extent.Text -eq '$iscc' -and $n.CommandElements[2].Extent.Text -eq '$isccArgs' }, $true) } else { $null }
$signIsccArgTexts = if ($null -ne $signIsccArgsAssign) { @($signIsccArgsAssign.Right.FindAll({ param($n) $n -is [Management.Automation.Language.StringConstantExpressionAst] -or $n -is [Management.Automation.Language.ExpandableStringExpressionAst] }, $true) | ForEach-Object { $_.Extent.Text }) } else { @() }
Assert-Project ($null -ne $signIsccCall -and ($signIsccArgTexts -contains '"/DSignRelease"') -and ($signIsccArgTexts -match '^"/DMySignedUninstallerDir=').Count -gt 0 -and ($signIsccArgTexts -match '^"/SClipOcrSign=').Count -gt 0) "Build script sign branch must pass /DSignRelease, /DMySignedUninstallerDir=, and /SClipOcrSign= in `$isccArgs to Invoke-NativeChecked `$iscc."
Assert-Project ($publishText -notmatch (Get-NativeCallPattern 'git' '(?:commit|add)')) "Publish script must not create commits."
Assert-Project (Test-Path -LiteralPath (Join-Path $repoRoot "docs\OCR_PACKAGING.md") -PathType Leaf) "OCR deployment guide is missing."

# A click on a github.com address of a PowerPoint file, relative ones included, ends in
# "Error loading page": GitHub opens it as a page. Only the raw address downloads it.
$rawAddress = "https://raw.githubusercontent.com/KwangBeomPark/01_ClipOCR-Pro/main/"
foreach ($readme in "README.md", "README.ko.md", "README.pl.md") {
    $readmeText = [IO.File]::ReadAllText((Join-Path $repoRoot $readme), [Text.Encoding]::UTF8)
    $manualLinks = @([regex]::Matches($readmeText, '(?:\]\(|href=")([^)"\s]+\.pptx?(?:[?#][^)"\s]*)?)[)"]') | ForEach-Object { $_.Groups[1].Value })
    Assert-Project ($manualLinks.Count -gt 0) "$readme has no link to the PowerPoint manual."
    foreach ($manualLink in $manualLinks) {
        $isRaw = $manualLink.StartsWith($rawAddress, [StringComparison]::Ordinal)
        Assert-Project $isRaw "PowerPoint link in $readme must start with ${rawAddress}: $manualLink"
        if ($isRaw) { Assert-Project (Test-Path -LiteralPath (Join-Path $repoRoot $manualLink.Substring($rawAddress.Length)) -PathType Leaf) "Broken link in ${readme}: $manualLink" }
    }
}

if ($failures.Count -gt 0) {
    # Write-Error would become terminating under $ErrorActionPreference = "Stop" and hide the rest.
    foreach ($failure in $failures) {
        [Console]::Error.WriteLine("FAIL: $failure")
    }
    exit 1
}

Write-Host "ClipOCR-Pro static checks: PASS"
