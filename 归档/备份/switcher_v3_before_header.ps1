param([string]$Apply = '', [switch]$List, [string]$Snapshot = '', [string]$SnapMode = 'icons', [string]$SnapSet = '', [string]$SnapFilter = '')

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$PacksRoot = Join-Path $Root 'packs'
$ThemesFile = Join-Path $Root 'themes_v2.json'
$WallpaperLib = 'C:\Users\Administrator\Pictures\田曦薇壁纸库'
$WallStateFile = Join-Path $Root 'wall_state.json'

$ClsidMap = [ordered]@{
    recycle      = '{645FF040-5081-101B-9F08-00AA002F954E}'
    pc           = '{20D04FE0-3AEA-1069-A2D8-08002B30309D}'
    userfiles    = '{59031A47-3F72-44A7-89C5-5595FE6B30EE}'
    network      = '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}'
    controlpanel = '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}'
}
$BaseKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID'
$DriveRoot = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons'
$DefaultStyle = '默认'

$script:PackDefs = @()
if (Test-Path $ThemesFile) {
    $raw = Get-Content -LiteralPath $ThemesFile -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($p in $raw.packs) {
        $script:PackDefs += [pscustomobject]@{
            Id       = [string]$p.id
            Name     = [string]$p.name
            Desc     = [string]$p.desc
            Cat      = [string]$p.cat
            CatName  = [string]$p.cat_name
            Preview  = [string]$p.preview
            Version  = [string]$p.version
        }
    }
}
if ($script:PackDefs.Count -eq 0) { throw "找不到主题清单：$ThemesFile" }

$WallManifestFile = Join-Path $WallpaperLib '00_总览\壁纸库清单.json'
$script:WallSets = @()
if (Test-Path -LiteralPath $WallManifestFile) {
    $wm = Get-Content -LiteralPath $WallManifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($m in $wm) {
        $files = @($m.files | ForEach-Object { [string]$_ })
        $cf = [string]$m.cover_file
        if (-not $cf -and $files.Count -gt 0) { $cf = $files[0] }
        $script:WallSets += [pscustomobject]@{
            Id       = [string]$m.id
            Cat      = [string]$m.cat
            CatName  = [string]$m.cat_name
            Title    = [string]$m.title
            Origin   = [string]$m.origin
            Count    = [int]$m.count
            MaxW     = [int]$m.max_w
            MaxH     = [int]$m.max_h
            Dir      = [string]$m.dir
            CoverFile = $cf
            Files    = $files
        }
    }
}
$script:WallTotalImages = 0
foreach ($s in $script:WallSets) { $script:WallTotalImages += $s.Files.Count }
$script:LastLockWall = ''
if (Test-Path -LiteralPath $WallStateFile) {
    try {
        $ws = Get-Content -LiteralPath $WallStateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:LastLockWall = [string]$ws.lock
    }
    catch { }
}

function Resolve-StyleId([string]$q) {
    if (-not $q) { return '' }
    if ($q -eq $DefaultStyle -or $q -eq 'default' -or $q -eq 'Windows默认') { return $DefaultStyle }
    foreach ($p in $script:PackDefs) { if ($p.Id -eq $q) { return $p.Id } }
    $hit = @($script:PackDefs | Where-Object { $_.Id.StartsWith($q, [System.StringComparison]::OrdinalIgnoreCase) -or $_.Name -eq $q -or $_.Name.Contains($q) })
    if ($hit.Count -eq 1) { return $hit[0].Id }
    if ($hit.Count -gt 1) { throw ("匹配到多套风格，请写完整 ID：" + (($hit | ForEach-Object { $_.Id }) -join ', ')) }
    throw "找不到风格：$q"
}

function Resolve-PackDir([string]$id) { return (Join-Path $PacksRoot $id) }

function Apply-Style([string]$id) {
    if ($id -eq $DefaultStyle) {
        $sys = Join-Path $env:SystemRoot 'System32\imageres.dll'
        $vals = @{ recycle = '-55'; pc = '-109'; userfiles = '-123'; network = '-25'; controlpanel = '-27' }
        foreach ($k in $ClsidMap.Keys) {
            $key = Join-Path $BaseKey ($ClsidMap[$k] + '\DefaultIcon')
            if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
            Set-ItemProperty -Path $key -Name '(default)' -Value ($sys + ',' + $vals[$k])
            if ($k -eq 'recycle') {
                Set-ItemProperty -Path $key -Name 'empty' -Value ($sys + ',-55')
                Set-ItemProperty -Path $key -Name 'full' -Value ($sys + ',-54')
            }
        }
        foreach ($d in @('C', 'D', 'E')) {
            $dk = Join-Path $DriveRoot $d
            if (Test-Path $dk) { Remove-Item -Path $dk -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }
    else {
        $dir = Resolve-PackDir $id
        if (-not (Test-Path (Join-Path $dir 'recycle-empty.ico'))) { throw "找不到图标包：$dir" }
        foreach ($k in $ClsidMap.Keys) {
            $key = Join-Path $BaseKey ($ClsidMap[$k] + '\DefaultIcon')
            if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
            if ($k -eq 'recycle') { $p = Join-Path $dir 'recycle-empty.ico' } else { $p = Join-Path $dir ($k + '.ico') }
            Set-ItemProperty -Path $key -Name '(default)' -Value ($p + ',0')
            if ($k -eq 'recycle') {
                $pe = Join-Path $dir 'recycle-empty.ico'
                $pf = Join-Path $dir 'recycle-full.ico'
                Set-ItemProperty -Path $key -Name 'empty' -Value ($pe + ',0')
                Set-ItemProperty -Path $key -Name 'full' -Value ($pf + ',0')
            }
        }
        foreach ($d in @('C', 'D', 'E')) {
            $dk = Join-Path $DriveRoot ($d + '\DefaultIcon')
            if (-not (Test-Path $dk)) { New-Item -Path $dk -Force | Out-Null }
            $p = Join-Path $dir ('drive-' + $d.ToLower() + '.ico')
            Set-ItemProperty -Path $dk -Name '(default)' -Value ($p + ',0')
        }
    }
    & "$env:SystemRoot\System32\ie4uinit.exe" -show 2>$null
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 1200
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Start-Sleep -Milliseconds 1200
}

function Get-CurrentStyle {
    try {
        $key = Join-Path $BaseKey ($ClsidMap['recycle'] + '\DefaultIcon')
        $cur = (Get-ItemProperty -Path $key -ErrorAction Stop).'(default)'
    }
    catch { return $DefaultStyle }
    if (-not $cur) { return $DefaultStyle }
    if ($cur -like '*imageres.dll*') { return $DefaultStyle }
    foreach ($p in $script:PackDefs) { if ($cur -like ('*' + $p.Id + '*')) { return $p.Id } }
    return ''
}

function Get-StyleDisplayName([string]$id) {
    if ($id -eq $DefaultStyle) { return 'Windows · 默认图标' }
    foreach ($p in $script:PackDefs) { if ($p.Id -eq $id) { return $p.Name } }
    return '未识别的风格'
}

# ---- CLI ----
if ($List) {
    Write-Output ("共 {0} 套可选风格：" -f $script:PackDefs.Count)
    foreach ($p in $script:PackDefs) { Write-Output ("{0}`t{1}`t{2}" -f $p.Id, $p.CatName, $p.Name) }
    exit 0
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    if ($Apply) {
        $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -Apply "' + $Apply + '"'
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $arg -Wait
        exit
    }
    $extra = ''
    if ($SnapMode -and $SnapMode -ne 'icons') { $extra += (' -SnapMode ' + $SnapMode) }
    if ($SnapSet) { $extra += (' -SnapSet "' + $SnapSet + '"') }
    $arg = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $PSCommandPath + '"' + $extra
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $arg | Out-Null
    exit
}
if ($Apply) {
    $rid = Resolve-StyleId $Apply
    Apply-Style $rid
    Write-Output ('已切换：' + $rid + ' ' + (Get-StyleDisplayName $rid))
    exit 0
}

# =====================================================================
#  GUI v3.0 — 奶油白 × 玫瑰粉 清爽画廊风
# =====================================================================
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
if (-not ('TxwNative' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class TxwNative {
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, string lParam);
}
'@
}
[System.Windows.Forms.Application]::EnableVisualStyles()

function Load-Bitmap([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $ms = New-Object System.IO.MemoryStream(, $bytes)
        $img = [System.Drawing.Image]::FromStream($ms)
        $bmp = New-Object System.Drawing.Bitmap($img)
        $img.Dispose(); $ms.Dispose()
        return $bmp
    }
    catch { return $null }
}

function Set-RoundRegion($ctrl, [int]$radius) {
    try {
        $w = [single]$ctrl.Width; $h = [single]$ctrl.Height
        if ($w -lt 2 -or $h -lt 2) { return }
        $d = [single]($radius * 2)
        if ($d -gt $w) { $d = $w }
        if ($d -gt $h) { $d = $h }
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.AddArc(0, 0, $d, $d, 180, 90)
        $path.AddArc($w - $d, 0, $d, $d, 270, 90)
        $path.AddArc($w - $d, $h - $d, $d, $d, 0, 90)
        $path.AddArc(0, $h - $d, $d, $d, 90, 90)
        $path.CloseFigure()
        $rgn = New-Object System.Drawing.Region($path)
        $old = $ctrl.Region
        $ctrl.Region = $rgn
        if ($old) { try { $old.Dispose() } catch { } }
        $path.Dispose()
    }
    catch { }
}

function Set-DoubleBuffered($ctrl) {
    try {
        $prop = $ctrl.GetType().GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance,NonPublic')
        if ($prop) { $prop.SetValue($ctrl, $true, $null) }
    }
    catch { }
}

# ---------- 调色板 ----------
$C_Page       = [System.Drawing.Color]::FromArgb(248, 243, 239)
$C_Surface    = [System.Drawing.Color]::FromArgb(255, 255, 255)
$C_Text       = [System.Drawing.Color]::FromArgb(48, 37, 43)
$C_SubText    = [System.Drawing.Color]::FromArgb(104, 88, 96)
$C_Muted      = [System.Drawing.Color]::FromArgb(150, 134, 142)
$C_Border     = [System.Drawing.Color]::FromArgb(236, 225, 220)
$C_Accent     = [System.Drawing.Color]::FromArgb(201, 84, 122)
$C_AccentDark = [System.Drawing.Color]::FromArgb(170, 62, 98)
$C_AccentSoft = [System.Drawing.Color]::FromArgb(253, 235, 240)
$C_AccentHov  = [System.Drawing.Color]::FromArgb(250, 223, 231)
$C_Hover      = [System.Drawing.Color]::FromArgb(255, 248, 250)
$C_Green      = [System.Drawing.Color]::FromArgb(40, 137, 108)
$C_Amber      = [System.Drawing.Color]::FromArgb(184, 117, 20)
$C_Red        = [System.Drawing.Color]::FromArgb(198, 66, 66)
$C_ImageBg    = [System.Drawing.Color]::FromArgb(245, 238, 240)
$C_BeigeSoft  = [System.Drawing.Color]::FromArgb(246, 237, 233)
$C_GrayBadge  = [System.Drawing.Color]::FromArgb(142, 127, 134)
$C_BorderHover  = [System.Drawing.Color]::FromArgb(240, 190, 206)
$C_AccentBorder = [System.Drawing.Color]::FromArgb(226, 142, 172)
$C_GreenSoft    = [System.Drawing.Color]::FromArgb(232, 245, 239)

function Get-CardPanel($s) {
    $p = $s
    while ($p -and $p.Parent -and -not ($p.Parent -is [System.Windows.Forms.FlowLayoutPanel])) { $p = $p.Parent }
    return $p
}

function Set-CardVisual($panel, [string]$state) {
    if (-not $panel) { return }
    if ([string]$panel.UiState -eq $state) { return }
    $panel.UiState = $state
    switch ($state) {
        'hover' { $panel.BackColor = $C_Hover }
        'current' { $panel.BackColor = $C_AccentSoft }
        default { $panel.BackColor = $C_Surface }
    }
    $panel.Invalidate()
}

function Add-CardBorder($panel, [int]$radius) {
    $panel | Add-Member -MemberType NoteProperty -Name UiState -Value 'normal' -Force
    $panel.Add_Paint({
        param($s, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $st = [string]$s.UiState
            if ($st -eq 'current') { $col = $C_AccentBorder } elseif ($st -eq 'hover') { $col = $C_BorderHover } else { $col = $C_Border }
            $pen = New-Object System.Drawing.Pen($col, 1)
            $x1 = [single]$s.Width - 1.5; $y1 = [single]$s.Height - 1.5
            $d = [single]($radius * 2 - 1)
            $path = New-Object System.Drawing.Drawing2D.GraphicsPath
            $path.AddArc(0.5, 0.5, $d, $d, 180, 90)
            $path.AddArc($x1 - $d, 0.5, $d, $d, 270, 90)
            $path.AddArc($x1 - $d, $y1 - $d, $d, $d, 0, 90)
            $path.AddArc(0.5, $y1 - $d, $d, $d, 90, 90)
            $path.CloseFigure()
            $g.DrawPath($pen, $path)
            $pen.Dispose(); $path.Dispose()
        }
        catch { }
    })
}

function Set-ButtonStyle($b, [string]$kind) {
    switch ($kind) {
        'primary' {
            $b.BackColor = $C_Accent; $b.ForeColor = [System.Drawing.Color]::White
            $b.FlatAppearance.BorderSize = 0
            $b.FlatAppearance.MouseOverBackColor = $C_AccentDark
            $b.FlatAppearance.MouseDownBackColor = $C_AccentDark
        }
        'soft' {
            $b.BackColor = $C_AccentSoft; $b.ForeColor = $C_Accent
            $b.FlatAppearance.BorderSize = 0
            $b.FlatAppearance.MouseOverBackColor = $C_AccentHov
            $b.FlatAppearance.MouseDownBackColor = $C_AccentHov
        }
        'ghost' {
            $b.BackColor = $C_Surface; $b.ForeColor = $C_SubText
            $b.FlatAppearance.BorderSize = 1
            $b.FlatAppearance.BorderColor = $C_Border
            $b.FlatAppearance.MouseOverBackColor = $C_AccentSoft
            $b.FlatAppearance.MouseDownBackColor = $C_AccentHov
        }
        'tab' {
            $b.BackColor = $C_BeigeSoft; $b.ForeColor = $C_SubText
            $b.FlatAppearance.BorderSize = 0
            $b.FlatAppearance.MouseOverBackColor = $C_AccentSoft
            $b.FlatAppearance.MouseDownBackColor = $C_AccentHov
        }
        'tabActive' {
            $b.BackColor = $C_Accent; $b.ForeColor = [System.Drawing.Color]::White
            $b.FlatAppearance.BorderSize = 0
            $b.FlatAppearance.MouseOverBackColor = $C_Accent
            $b.FlatAppearance.MouseDownBackColor = $C_Accent
        }
    }
}

function New-PillButton([string]$text, [int]$x, [int]$y, [int]$w, [int]$h, [string]$kind = 'ghost') {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Size = New-Object System.Drawing.Size($w, $h)
    $b.FlatStyle = 'Flat'
    $b.TabStop = $false
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold)
    Set-ButtonStyle $b $kind
    Set-RoundRegion $b ([int]($h / 2))
    return $b
}

# ---------- 窗体 ----------
$script:Cards = @{}
$script:CardPanels = New-Object System.Collections.ArrayList
$script:CurrentId = Get-CurrentStyle
$script:Filter = 'all'
$script:Applying = $false
$script:Mode = 'icons'

$form = New-Object System.Windows.Forms.Form
$form.Text = '田曦薇 · 风格馆'
$form.ClientSize = New-Object System.Drawing.Size(1260, 840)
$form.MinimumSize = New-Object System.Drawing.Size(1120, 720)
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$fitH = [Math]::Min(840, [Math]::Max(700, $wa.Height - 50))
$fitW = [Math]::Min(1260, [Math]::Max(1120, $wa.Width - 60))
$form.ClientSize = New-Object System.Drawing.Size($fitW, $fitH)
$form.StartPosition = 'CenterScreen'
$form.BackColor = $C_Page
$form.ForeColor = $C_Text
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5)
$form.KeyPreview = $true
Set-DoubleBuffered $form
$appIcoPath = Join-Path $Root 'ui_icons\app.ico'
if (Test-Path -LiteralPath $appIcoPath) { try { $form.Icon = New-Object System.Drawing.Icon($appIcoPath) } catch { } }

# ---------- 头部（三段式：品牌 / 模式切换 / 搜索与工具） ----------
$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'
$header.Height = 112
$header.BackColor = [System.Drawing.Color]::FromArgb(255, 252, 250)
$hbmp = New-Object System.Drawing.Bitmap(1260, 112)
$hg = [System.Drawing.Graphics]::FromImage($hbmp)
try {
    $hg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $hrect = New-Object System.Drawing.Rectangle(0, 0, 1260, 112)
    $hbrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($hrect, [System.Drawing.Color]::FromArgb(255, 253, 251), [System.Drawing.Color]::FromArgb(255, 244, 246), [System.Drawing.Drawing2D.LinearGradientMode]::Horizontal)
    $hg.FillRectangle($hbrush, $hrect)
    $hbrush.Dispose()
}
finally { $hg.Dispose() }
$header.BackgroundImage = $hbmp
$header.BackgroundImageLayout = 'Stretch'
$form.Controls.Add($header)

$brand = New-Object System.Windows.Forms.Label
$brand.Text = '薇'
$brand.Location = New-Object System.Drawing.Point(24, 14)
$brand.Size = New-Object System.Drawing.Size(36, 36)
$brand.BackColor = $C_Accent
$brand.ForeColor = [System.Drawing.Color]::White
$brand.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 15, [System.Drawing.FontStyle]::Bold)
$brand.TextAlign = 'MiddleCenter'
Set-RoundRegion $brand 18
$header.Controls.Add($brand)

$title = New-Object System.Windows.Forms.Label
$title.Text = '田曦薇 · 风格馆'
$title.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 16, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = $C_Text
$title.BackColor = [System.Drawing.Color]::Transparent
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(70, 16)
$header.Controls.Add($title)

# 模式切换：合并为一个胶囊分段控件，居中
$segPanel = New-Object System.Windows.Forms.Panel
$segPanel.Location = New-Object System.Drawing.Point(536, 14)
$segPanel.Size = New-Object System.Drawing.Size(188, 36)
$segPanel.BackColor = $C_BeigeSoft
Set-RoundRegion $segPanel 18
$header.Controls.Add($segPanel)

$btnModeIcons = New-PillButton '图标风格' 3 3 88 30 'primary'
$btnModeWall = New-PillButton '壁纸切换' 97 3 88 30 'tab'
$btnModeIcons.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold)
$btnModeWall.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold)
$segPanel.Controls.AddRange(@($btnModeIcons, $btnModeWall))

# 右侧：搜索框 + 随机 + 三个图标按钮（外层做 1px 描边，内层白底圆角）
$searchBox = New-Object System.Windows.Forms.Panel
$searchBox.Location = New-Object System.Drawing.Point(848, 16)
$searchBox.Size = New-Object System.Drawing.Size(234, 32)
$searchBox.BackColor = [System.Drawing.Color]::FromArgb(228, 214, 209)
$searchBox.Anchor = 'Top, Right'
Set-RoundRegion $searchBox 16
$header.Controls.Add($searchBox)

$searchInner = New-Object System.Windows.Forms.Panel
$searchInner.Location = New-Object System.Drawing.Point(1, 1)
$searchInner.Size = New-Object System.Drawing.Size(232, 30)
$searchInner.BackColor = $C_Surface
Set-RoundRegion $searchInner 15
$searchBox.Controls.Add($searchInner)

$searchIcon = New-Object System.Windows.Forms.PictureBox
$searchIcon.Location = New-Object System.Drawing.Point(11, 7)
$searchIcon.Size = New-Object System.Drawing.Size(16, 16)
$searchIcon.BackColor = [System.Drawing.Color]::Transparent
$searchIcon.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
$si = Load-Bitmap (Join-Path $Root 'ui_icons\search.png')
if ($si) { $searchIcon.Image = $si }
$searchInner.Controls.Add($searchIcon)

$txtSearch = New-Object System.Windows.Forms.TextBox
$txtSearch.Location = New-Object System.Drawing.Point(33, 4)
$txtSearch.Size = New-Object System.Drawing.Size(166, 22)
$txtSearch.BackColor = $C_Surface
$txtSearch.ForeColor = $C_Text
$txtSearch.BorderStyle = 'None'
$txtSearch.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5)
$searchInner.Controls.Add($txtSearch)

$btnClearSearch = New-Object System.Windows.Forms.Button
$btnClearSearch.Text = '×'
$btnClearSearch.Location = New-Object System.Drawing.Point(204, 5)
$btnClearSearch.Size = New-Object System.Drawing.Size(20, 20)
$btnClearSearch.FlatStyle = 'Flat'
$btnClearSearch.TabStop = $false
$btnClearSearch.Cursor = [System.Windows.Forms.Cursors]::Hand
$btnClearSearch.BackColor = $C_Surface
$btnClearSearch.ForeColor = $C_Muted
$btnClearSearch.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 11, [System.Drawing.FontStyle]::Bold)
$btnClearSearch.FlatAppearance.BorderSize = 0
$btnClearSearch.FlatAppearance.MouseOverBackColor = $C_AccentSoft
$btnClearSearch.FlatAppearance.MouseDownBackColor = $C_AccentHov
$btnClearSearch.Visible = $false
Set-RoundRegion $btnClearSearch 10
$searchInner.Controls.Add($btnClearSearch)

$script:PhText = '搜索风格 / 壁纸…'
$script:PhActive = $true
$txtSearch.Text = $script:PhText
$txtSearch.ForeColor = $C_Muted
$searchInner.Add_Click({ $txtSearch.Focus() })
$searchIcon.Add_Click({ $txtSearch.Focus() })
$txtSearch.Add_Enter({
        if ($script:PhActive) {
            $script:PhActive = $false
            $txtSearch.Text = ''
            $txtSearch.ForeColor = $C_Text
        }
    })
$txtSearch.Add_Leave({
        if ($txtSearch.Text.Trim().Length -eq 0) {
            $script:PhActive = $true
            $txtSearch.Text = $script:PhText
            $txtSearch.ForeColor = $C_Muted
            $btnClearSearch.Visible = $false
        }
    })

$btnRandom = New-PillButton '随机' 1092 16 64 32 'soft'
$btnRandom.Anchor = 'Top, Right'
$btnRandom.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold)
$header.Controls.Add($btnRandom)

function New-HeaderIconButton([string]$iconFile, [int]$x) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = ''
    $b.Location = New-Object System.Drawing.Point($x, 16)
    $b.Size = New-Object System.Drawing.Size(32, 32)
    $b.FlatStyle = 'Flat'
    $b.TabStop = $false
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.BackColor = $C_BeigeSoft
    $b.FlatAppearance.BorderSize = 0
    $b.FlatAppearance.MouseOverBackColor = $C_AccentSoft
    $b.FlatAppearance.MouseDownBackColor = $C_AccentHov
    $img = Load-Bitmap (Join-Path $Root ('ui_icons\' + $iconFile))
    if ($img) { $b.Image = $img }
    $b.ImageAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    Set-RoundRegion $b 16
    $b.Anchor = 'Top, Right'
    return $b
}
$btnWallDir = New-HeaderIconButton 'folder.png' 1166
$btnPacks = New-HeaderIconButton 'grid.png' 1204
$header.Controls.AddRange(@($btnWallDir, $btnPacks))

$tip = New-Object System.Windows.Forms.ToolTip
$tip.AutoPopDelay = 5000; $tip.InitialDelay = 260; $tip.ReshowDelay = 100; $tip.ShowAlways = $true
$tip.SetToolTip($btnWallDir, '打开壁纸库文件夹')
$tip.SetToolTip($btnPacks, '打开图标包目录')
$tip.SetToolTip($btnRandom, '随机切换（F5）')
$tip.SetToolTip($txtSearch, '搜索风格、妆容或壁纸标题（Ctrl+F）')

$tabs = New-Object System.Windows.Forms.FlowLayoutPanel
$tabs.Location = New-Object System.Drawing.Point(24, 74)
$tabs.Size = New-Object System.Drawing.Size(1212, 30)
$tabs.BackColor = [System.Drawing.Color]::Transparent
$tabs.WrapContents = $false
$tabs.Anchor = 'Top, Left, Right'
$header.Controls.Add($tabs)

$wallTabs = New-Object System.Windows.Forms.FlowLayoutPanel
$wallTabs.Location = New-Object System.Drawing.Point(24, 74)
$wallTabs.Size = New-Object System.Drawing.Size(1212, 30)
$wallTabs.BackColor = [System.Drawing.Color]::Transparent
$wallTabs.WrapContents = $false
$wallTabs.Anchor = 'Top, Left, Right'
$wallTabs.Visible = $false
$header.Controls.Add($wallTabs)

$headerLine = New-Object System.Windows.Forms.Panel
$headerLine.Dock = 'Bottom'
$headerLine.Height = 1
$headerLine.BackColor = $C_Border
$header.Controls.Add($headerLine)

# ---------- 内容区 + 底栏 ----------
$statusBar = New-Object System.Windows.Forms.Panel
$statusBar.Dock = 'Bottom'
$statusBar.Height = 34
$statusBar.BackColor = [System.Drawing.Color]::FromArgb(255, 252, 250)
$form.Controls.Add($statusBar)
$statusLine = New-Object System.Windows.Forms.Panel
$statusLine.Dock = 'Top'
$statusLine.Height = 1
$statusLine.BackColor = $C_Border
$statusBar.Controls.Add($statusLine)

$status = New-Object System.Windows.Forms.Label
$status.Location = New-Object System.Drawing.Point(20, 8)
$status.Size = New-Object System.Drawing.Size(900, 20)
$status.BackColor = [System.Drawing.Color]::Transparent
$status.ForeColor = $C_Green
$status.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$status.TextAlign = 'MiddleLeft'
$status.AutoEllipsis = $true
$statusBar.Controls.Add($status)

$lblCount = New-Object System.Windows.Forms.Label
$lblCount.ForeColor = $C_Accent
$lblCount.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 8.5, [System.Drawing.FontStyle]::Bold)
$lblCount.AutoSize = $true
$lblCount.BackColor = [System.Drawing.Color]::Transparent
$lblCount.Anchor = 'Top, Right'
$lblCount.Location = New-Object System.Drawing.Point(1120, 9)
$statusBar.Controls.Add($lblCount)

$content = New-Object System.Windows.Forms.FlowLayoutPanel
$content.Dock = 'Fill'
$content.BackColor = $C_Page
$content.AutoScroll = $true
$content.WrapContents = $true
$content.FlowDirection = 'LeftToRight'
$content.Padding = New-Object System.Windows.Forms.Padding(30, 12, 8, 14)
$form.Controls.Add($content)
Set-DoubleBuffered $content

$wallPanel = New-Object System.Windows.Forms.Panel
$wallPanel.Dock = 'Fill'
$wallPanel.BackColor = $C_Page
$wallPanel.Visible = $false
$form.Controls.Add($wallPanel)
Set-DoubleBuffered $wallPanel

$lblEmpty = New-Object System.Windows.Forms.Label
$lblEmpty.AutoSize = $false
$lblEmpty.Height = 34
$lblEmpty.TextAlign = 'MiddleCenter'
$lblEmpty.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10.5)
$lblEmpty.ForeColor = $C_Muted
$lblEmpty.BackColor = $C_Page
$lblEmpty.Visible = $false
$form.Controls.Add($lblEmpty)

function Show-EmptyState([string]$text) {
    if ($script:Mode -eq 'wall') {
        $lblEmpty.SetBounds($wallPanel.Left, $wallPanel.Top + 150, [Math]::Max(200, $wallLeft.Width), 34)
    }
    else {
        $lblEmpty.SetBounds($content.Left, $content.Top + 150, $content.Width, 34)
    }
    $lblEmpty.Text = $text
    $lblEmpty.Visible = $true
    $lblEmpty.BringToFront()
}

# ---------- 通用筛选标签 ----------
$script:TabFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold)
$script:TabButtons = @()
$script:WallTabButtons = @()

function New-FilterTab($parent, [string]$text, [string]$id) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Tag = $id
    $b.Height = 30
    $tw = [System.Windows.Forms.TextRenderer]::MeasureText($text, $script:TabFont).Width + 26
    if ($tw -lt 56) { $tw = 56 }
    $b.Width = $tw
    $b.Margin = New-Object System.Windows.Forms.Padding(0, 0, 7, 0)
    $b.FlatStyle = 'Flat'
    $b.TabStop = $false
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Font = $script:TabFont
    Set-ButtonStyle $b 'tab'
    Set-RoundRegion $b 15
    $parent.Controls.Add($b)
    return $b
}

function Update-TabStyles($list, [string]$active) {
    foreach ($tb in $list) {
        if ($tb.Tag -eq $active) { Set-ButtonStyle $tb 'tabActive' } else { Set-ButtonStyle $tb 'tab' }
    }
}

# ---------- 图标模式 ----------
$script:CatNames = [ordered]@{ '01' = '古风'; '02' = '新中式'; '03' = '杂志'; '04' = '复古'; '05' = '甜酷'; '06' = '清冷'; '07' = '元气'; '08' = '梦幻'; '09' = '红毯'; '10' = '日常' }

function Add-CategoryTab([string]$id, [string]$text) {
    $b = New-FilterTab $tabs $text $id
    $b.Add_Click({
            param($s, $e)
            $script:Filter = [string]$s.Tag
            Update-TabStyles $script:TabButtons $script:Filter
            Update-Filter
        })
    $script:TabButtons += $b
}

$catCounts = @{}
foreach ($p in $script:PackDefs) {
    if (-not $catCounts.ContainsKey($p.Cat)) { $catCounts[$p.Cat] = 0 }
    $catCounts[$p.Cat]++
}
Add-CategoryTab 'all' ('全部 ' + $script:PackDefs.Count)
foreach ($k in $script:CatNames.Keys) {
    $n = 0; if ($catCounts.ContainsKey($k)) { $n = $catCounts[$k] }
    Add-CategoryTab $k ($script:CatNames[$k] + ' ' + $n)
}
Add-CategoryTab 'default' 'Windows 默认'
Update-TabStyles $script:TabButtons 'all'

function Update-CurrentUI {
    foreach ($card in $script:CardPanels) {
        $isCur = ($card.Id -eq $script:CurrentId)
        if ($isCur) { Set-CardVisual $card.Panel 'current'; $card.NameLabel.ForeColor = $C_AccentDark }
        else { Set-CardVisual $card.Panel 'normal'; $card.NameLabel.ForeColor = $C_Text }
        if ($card.Badge -and $card.Id -ne $DefaultStyle) { $card.Badge.Visible = $isCur }
    }
    $status.ForeColor = $C_Green
    $status.Text = ('● 当前图标风格：' + (Get-StyleDisplayName $script:CurrentId))
}

function Invoke-Apply([string]$id) {
    if ($script:Applying) { return }
    $script:Applying = $true
    try {
        $nm = Get-StyleDisplayName $id
        $status.ForeColor = $C_Amber
        $status.Text = ('正在切换：' + $nm + ' … 资源管理器刷新中')
        [System.Windows.Forms.Application]::DoEvents()
        Apply-Style $id
        $script:CurrentId = $id
        Update-CurrentUI
        $status.ForeColor = $C_Green
        $status.Text = ('✓ 已切换：' + $nm)
    }
    catch {
        $status.ForeColor = $C_Red
        $status.Text = ('切换失败：' + $_.Exception.Message)
    }
    finally { $script:Applying = $false }
}

function Update-Filter {
    $q = if ($script:PhActive) { '' } else { $txtSearch.Text.Trim().ToLower() }
    $shown = 0
    foreach ($card in $script:CardPanels) {
        $ok = $true
        if ($card.Id -eq $DefaultStyle) {
            $ok = ($script:Filter -eq 'all' -or $script:Filter -eq 'default')
            if ($q -ne '' -and -not ('windows 默认 系统 原版'.Contains($q))) { $ok = $false }
        }
        else {
            if ($script:Filter -eq 'default') { $ok = $false }
            elseif ($script:Filter -ne 'all' -and $card.Cat -ne $script:Filter) { $ok = $false }
            if ($ok -and $q -ne '') {
                $hay = ($card.Id + ' ' + $card.Name + ' ' + $card.CatName + ' ' + $card.Desc).ToLower()
                if (-not $hay.Contains($q)) { $ok = $false }
            }
        }
        $card.Panel.Visible = $ok
        if ($ok) { $shown++ }
    }
    $lblCount.Text = ('显示 ' + $shown + ' / ' + ($script:PackDefs.Count + 1) + ' 套')
    if ($shown -eq 0 -and $script:Mode -ne 'wall') { Show-EmptyState '没有找到匹配的图标风格，试试其它关键词或切换分类' }
    elseif ($script:Mode -ne 'wall') { $lblEmpty.Visible = $false }
    $content.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
}

function New-ThemeCard([string]$id, [string]$name, [string]$subText, [string]$cat, [string]$catName, [string]$previewPath) {
    $cardW = 220; $cardH = 250
    $panel = New-Object System.Windows.Forms.Panel
    $panel.Size = New-Object System.Drawing.Size($cardW, $cardH)
    $panel.Margin = New-Object System.Windows.Forms.Padding(7)
    $panel.BackColor = $C_Surface
    $panel.Cursor = [System.Windows.Forms.Cursors]::Hand
    $panel.Tag = $id
    Set-RoundRegion $panel 18
    Add-CardBorder $panel 18
    $panel | Add-Member -MemberType NoteProperty -Name NameLabel -Value $null -Force

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.Size = New-Object System.Drawing.Size(192, 192)
    $pic.Location = New-Object System.Drawing.Point(14, 12)
    $pic.SizeMode = 'Zoom'
    $pic.BackColor = $C_ImageBg
    $pic.Cursor = [System.Windows.Forms.Cursors]::Hand
    $pic.Tag = $id
    Set-RoundRegion $pic 15
    $img = Load-Bitmap ([System.IO.Path]::GetFullPath((Join-Path $PacksRoot $previewPath)))
    if ($img) { $pic.Image = $img }
    $panel.Controls.Add($pic)

    $lblName = New-Object System.Windows.Forms.Label
    $lblName.Text = $name
    $lblName.Location = New-Object System.Drawing.Point(14, 212)
    $lblName.Size = New-Object System.Drawing.Size(192, 22)
    $lblName.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
    $lblName.ForeColor = $C_Text
    $lblName.BackColor = [System.Drawing.Color]::Transparent
    $lblName.TextAlign = 'MiddleCenter'
    $lblName.AutoEllipsis = $true
    $lblName.Cursor = [System.Windows.Forms.Cursors]::Hand
    $lblName.Tag = $id
    $panel.Controls.Add($lblName)

    $lblSub = New-Object System.Windows.Forms.Label
    $lblSub.Text = $subText
    $lblSub.Location = New-Object System.Drawing.Point(14, 233)
    $lblSub.Size = New-Object System.Drawing.Size(192, 16)
    $lblSub.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 8)
    $lblSub.ForeColor = $C_Muted
    $lblSub.BackColor = [System.Drawing.Color]::Transparent
    $lblSub.TextAlign = 'MiddleCenter'
    $lblSub.Cursor = [System.Windows.Forms.Cursors]::Hand
    $lblSub.Tag = $id
    $panel.Controls.Add($lblSub)
    $panel.NameLabel = $lblName
    if ($id -ne $DefaultStyle) {
        try { $tip.SetToolTip($pic, ('点击应用：' + $name)); $tip.SetToolTip($lblName, ('点击应用：' + $name)) } catch { }
    }

    $badge = New-Object System.Windows.Forms.Label
    if ($id -ne $DefaultStyle) {
        $badge.Text = '使用中'
        $badge.Size = New-Object System.Drawing.Size(54, 20)
        $badge.BackColor = $C_Accent
        $badge.ForeColor = [System.Drawing.Color]::White
        $badge.Visible = ($id -eq $script:CurrentId)
    }
    else {
        $badge.Text = '系统'
        $badge.Size = New-Object System.Drawing.Size(40, 20)
        $badge.BackColor = $C_GrayBadge
        $badge.ForeColor = [System.Drawing.Color]::White
    }
    $badge.Location = New-Object System.Drawing.Point(8, 8)
    $badge.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 8, [System.Drawing.FontStyle]::Bold)
    $badge.TextAlign = 'MiddleCenter'
    $badge.Cursor = [System.Windows.Forms.Cursors]::Hand
    $badge.Tag = $id
    Set-RoundRegion $badge 10
    $pic.Controls.Add($badge)

    $enterHandler = {
        param($s, $e)
        $p = Get-CardPanel $s
        if ($p -and $p.Tag -ne $script:CurrentId) {
            Set-CardVisual $p 'hover'
            if ($p.NameLabel) { $p.NameLabel.ForeColor = $C_AccentDark }
        }
    }
    $leaveHandler = {
        param($s, $e)
        $p = Get-CardPanel $s
        if ($p -and $p.Tag -ne $script:CurrentId) {
            Set-CardVisual $p 'normal'
            if ($p.NameLabel) { $p.NameLabel.ForeColor = $C_Text }
        }
    }
    $clickHandler = {
        param($s, $e)
        Invoke-Apply ([string]$s.Tag)
    }

    foreach ($ctl in @($panel, $pic, $lblName, $lblSub, $badge)) {
        $ctl.Add_MouseEnter($enterHandler)
        $ctl.Add_MouseLeave($leaveHandler)
        $ctl.Add_Click($clickHandler)
    }
    $content.Controls.Add($panel)
    return [pscustomobject]@{ Id = $id; Cat = $cat; CatName = $catName; Name = $name; Desc = $subText; Panel = $panel; Badge = $badge; NameLabel = $lblName }
}

$sorted = @($script:PackDefs | Sort-Object Cat, @{ Expression = { if ($_.Version -eq '1.0') { 0 } else { 1 } } }, Id)
foreach ($p in $sorted) {
    if (-not (Test-Path (Join-Path $PacksRoot $p.Preview))) { continue }
    $card = New-ThemeCard $p.Id $p.Name ($p.CatName + ' · 9 枚头像') $p.Cat $p.CatName $p.Preview
    $script:CardPanels.Add($card) | Out-Null
}
$defCard = New-ThemeCard $DefaultStyle 'Windows · 默认图标' '系统原版 imageres · 随时还原' 'default' '系统默认' '..\default_preview.png'
$script:CardPanels.Add($defCard) | Out-Null

# ---------- 壁纸模式 ----------
$script:WallFilter = 'D'
$script:SelSid = ''
$script:SelIndex = 0
$script:SelFullPath = ''
$script:SelSet = $null
$script:WallCards = New-Object System.Collections.ArrayList
$script:WallTitleOverrides = @{}

$wallLeft = New-Object System.Windows.Forms.Panel
$wallLeft.Location = New-Object System.Drawing.Point(0, 0)
$wallLeft.Size = New-Object System.Drawing.Size(758, 640)
$wallLeft.BackColor = $C_Page
$wallPanel.Controls.Add($wallLeft)

$wallGrid = New-Object System.Windows.Forms.FlowLayoutPanel
$wallGrid.Dock = 'Fill'
$wallGrid.AutoScroll = $true
$wallGrid.WrapContents = $true
$wallGrid.FlowDirection = 'LeftToRight'
$wallGrid.BackColor = $C_Page
$wallGrid.Padding = New-Object System.Windows.Forms.Padding(16, 10, 0, 10)
$wallLeft.Controls.Add($wallGrid)
Set-DoubleBuffered $wallGrid

$wallRight = New-Object System.Windows.Forms.Panel
$wallRight.Location = New-Object System.Drawing.Point(758, 0)
$wallRight.Size = New-Object System.Drawing.Size(502, 640)
$wallRight.BackColor = $C_Surface
$wallPanel.Controls.Add($wallRight)

$wallActions = New-Object System.Windows.Forms.Panel
$wallActions.Dock = 'Bottom'
$wallActions.Height = 152
$wallActions.BackColor = [System.Drawing.Color]::FromArgb(252, 247, 245)
$wallRight.Controls.Add($wallActions)
$wallActLine = New-Object System.Windows.Forms.Panel
$wallActLine.Dock = 'Top'
$wallActLine.Height = 1
$wallActLine.BackColor = $C_Border
$wallActions.Controls.Add($wallActLine)

$wallInfo = New-Object System.Windows.Forms.Panel
$wallInfo.Dock = 'Fill'
$wallInfo.AutoScroll = $true
$wallInfo.BackColor = $C_Surface
$wallRight.Controls.Add($wallInfo)
$wallInfo.BringToFront()

$wallPreview = New-Object System.Windows.Forms.PictureBox
$wallPreview.Location = New-Object System.Drawing.Point(24, 20)
$wallPreview.Size = New-Object System.Drawing.Size(404, 300)
$wallPreview.SizeMode = 'Zoom'
$wallPreview.BackColor = $C_ImageBg
$wallPreview.Cursor = [System.Windows.Forms.Cursors]::Hand
Set-RoundRegion $wallPreview 16
$wallPreview.Add_Paint({
        param($s, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $pen = New-Object System.Drawing.Pen($C_Border, 1)
            $x1 = [single]$s.Width - 1.5; $y1 = [single]$s.Height - 1.5
            $d = [single]31
            $path = New-Object System.Drawing.Drawing2D.GraphicsPath
            $path.AddArc(0.5, 0.5, $d, $d, 180, 90)
            $path.AddArc($x1 - $d, 0.5, $d, $d, 270, 90)
            $path.AddArc($x1 - $d, $y1 - $d, $d, $d, 0, 90)
            $path.AddArc(0.5, $y1 - $d, $d, $d, 90, 90)
            $path.CloseFigure()
            $g.DrawPath($pen, $path)
            $pen.Dispose(); $path.Dispose()
        }
        catch { }
    })
$wallInfo.Controls.Add($wallPreview)
try { $tip.SetToolTip($wallPreview, '单击查看原图') } catch { }

$lblWallTitle = New-Object System.Windows.Forms.Label
$lblWallTitle.Location = New-Object System.Drawing.Point(24, 332)
$lblWallTitle.Size = New-Object System.Drawing.Size(404, 30)
$lblWallTitle.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 12, [System.Drawing.FontStyle]::Bold)
$lblWallTitle.ForeColor = $C_Text
$lblWallTitle.AutoEllipsis = $true
$lblWallTitle.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallTitle)

$lblWallMeta = New-Object System.Windows.Forms.Label
$lblWallMeta.Location = New-Object System.Drawing.Point(24, 364)
$lblWallMeta.Size = New-Object System.Drawing.Size(404, 22)
$lblWallMeta.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$lblWallMeta.ForeColor = $C_SubText
$lblWallMeta.AutoEllipsis = $true
$lblWallMeta.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallMeta)

$lblWallSrc = New-Object System.Windows.Forms.Label
$lblWallSrc.Location = New-Object System.Drawing.Point(24, 386)
$lblWallSrc.Size = New-Object System.Drawing.Size(404, 20)
$lblWallSrc.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 8.5)
$lblWallSrc.ForeColor = $C_Muted
$lblWallSrc.AutoEllipsis = $true
$lblWallSrc.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallSrc)

$lblWallHint = New-Object System.Windows.Forms.Label
$lblWallHint.Text = '单击左侧封面选套图 · ← → 切换单张 · 单击大图看原图'
$lblWallHint.Location = New-Object System.Drawing.Point(24, 408)
$lblWallHint.Size = New-Object System.Drawing.Size(404, 20)
$lblWallHint.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 8)
$lblWallHint.ForeColor = $C_Muted
$lblWallHint.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallHint)

$lblWallNow = New-Object System.Windows.Forms.Label
$lblWallNow.Text = ''
$lblWallNow.BackColor = $C_GreenSoft
$lblWallNow.ForeColor = $C_Green
$lblWallNow.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold)
$lblWallNow.TextAlign = 'MiddleCenter'
$lblWallNow.AutoEllipsis = $true
$lblWallNow.Visible = $false
$wallInfo.Controls.Add($lblWallNow)

$btnPrevImg = New-PillButton '◀ 上一张' 24 432 104 32 'soft'
$btnNextImg = New-PillButton '下一张 ▶' 324 432 104 32 'soft'
$lblImgIdx = New-Object System.Windows.Forms.Label
$lblImgIdx.Location = New-Object System.Drawing.Point(128, 432)
$lblImgIdx.Size = New-Object System.Drawing.Size(196, 32)
$lblImgIdx.TextAlign = 'MiddleCenter'
$lblImgIdx.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5, [System.Drawing.FontStyle]::Bold)
$lblImgIdx.ForeColor = $C_SubText
$lblImgIdx.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.AddRange(@($btnPrevImg, $lblImgIdx, $btnNextImg))

$btnSetDesktop = New-PillButton '设为桌面壁纸' 24 14 196 40 'primary'
$btnSetLock = New-PillButton '设为锁屏壁纸' 232 14 196 40 'primary'
$btnSetBoth = New-PillButton '同时设为桌面 + 锁屏壁纸' 24 62 404 36 'soft'
$btnWallRandom = New-PillButton '随机一张设为桌面' 24 108 196 32 'ghost'
$btnOpenSetFolder = New-PillButton '打开所在文件夹' 232 108 196 32 'ghost'
$btnSetDesktop.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10.5, [System.Drawing.FontStyle]::Bold)
$btnSetLock.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10.5, [System.Drawing.FontStyle]::Bold)
$btnWallRandom.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$btnOpenSetFolder.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$wallActions.Controls.AddRange(@($btnSetDesktop, $btnSetLock, $btnSetBoth, $btnWallRandom, $btnOpenSetFolder))

function Set-DesktopWallpaper([string]$path) {
    $desk = 'HKCU:\Control Panel\Desktop'
    Set-ItemProperty -Path $desk -Name WallpaperStyle -Value '10' -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $desk -Name TileWallpaper -Value '0' -ErrorAction SilentlyContinue
    $ok = [TxwNative]::SystemParametersInfo(20, 0, $path, 3)
    if (-not $ok) {
        $code = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw ('系统未接受桌面壁纸设置（Win32 错误 ' + $code + '）')
    }
    Start-Sleep -Milliseconds 350
}

function Set-LockScreenWallpaper([string]$src) {
    $destDir = Join-Path $env:SystemRoot 'Web\Screen'
    if (-not (Test-Path -LiteralPath $destDir)) { throw '找不到系统锁屏图片目录 C:\Windows\Web\Screen' }
    $ext = [System.IO.Path]::GetExtension($src)
    if (-not $ext) { $ext = '.jpg' }
    $dest = Join-Path $destDir ('TxwLock_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + $ext)
    Copy-Item -LiteralPath $src -Destination $dest -Force
    $csp = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
    if (-not (Test-Path $csp)) { New-Item -Path $csp -Force | Out-Null }
    New-ItemProperty -Path $csp -Name LockScreenImagePath -Value $dest -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $csp -Name LockScreenImageUrl -Value $dest -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $csp -Name LockScreenImageStatus -Value 1 -PropertyType DWord -Force | Out-Null
    try { Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' -Name RotatingLockScreenEnabled -Value 0 -ErrorAction SilentlyContinue } catch { }
    Get-ChildItem -LiteralPath $destDir -Filter 'TxwLock_*' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -Skip 1 | Remove-Item -Force -ErrorAction SilentlyContinue
    return $dest
}

function Get-DesktopWallpaperPath {
    try { return [string](Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallPaper -ErrorAction Stop).WallPaper } catch { return '' }
}
function Get-LockWallpaperPath {
    try { return [string](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP' -Name LockScreenImagePath -ErrorAction Stop).LockScreenImagePath } catch { return '' }
}
function Get-ShortWallName([string]$p) {
    if (-not $p) { return '系统默认' }
    if ($p.StartsWith($WallpaperLib, [System.StringComparison]::OrdinalIgnoreCase)) {
        $rel = $p.Substring($WallpaperLib.Length).TrimStart('\')
        $parts = $rel.Split('\')
        if ($parts.Count -ge 2) { return ($parts[$parts.Count - 2].Split('_')[0] + '/' + $parts[$parts.Count - 1]) }
    }
    return [System.IO.Path]::GetFileName($p)
}

function Test-SamePath([string]$a, [string]$b) {
    if (-not $a -or -not $b) { return $false }
    try { return ([System.IO.Path]::GetFullPath($a) -ieq [System.IO.Path]::GetFullPath($b)) }
    catch { return ($a -ieq $b) }
}

function Save-LockWallState([string]$p) {
    $script:LastLockWall = $p
    try {
        $o = [ordered]@{ lock = $p; updated = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }
        [System.IO.File]::WriteAllText($WallStateFile, ($o | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { }
}

function Update-WallUsageBadges {
    $d = ([string](Get-DesktopWallpaperPath)) -replace '/', '\'
    $l = ([string]$script:LastLockWall) -replace '/', '\'
    foreach ($c in $script:WallCards) {
        if (-not $c.UsageBadge) { continue }
        $pref = (((Join-Path $WallpaperLib $c.Dir) -replace '/', '\')).TrimEnd('\') + '\'
        $isD = ($d -and $d.StartsWith($pref, [System.StringComparison]::OrdinalIgnoreCase))
        $isL = ($l -and $l.StartsWith($pref, [System.StringComparison]::OrdinalIgnoreCase))
        if ($isD -and $isL) { $c.UsageBadge.Text = '桌面+锁屏'; $c.UsageBadge.Width = 58 }
        elseif ($isD) { $c.UsageBadge.Text = '桌面'; $c.UsageBadge.Width = 36 }
        elseif ($isL) { $c.UsageBadge.Text = '锁屏'; $c.UsageBadge.Width = 36 }
        $c.UsageBadge.Visible = [bool]($isD -or $isL)
        if ($c.UsageBadge.Visible) { Set-RoundRegion $c.UsageBadge 9 }
    }
}

function Update-WallNowPill {
    if (-not $lblWallNow) { return }
    $t = ''
    if ($script:SelFullPath) {
        $isD = Test-SamePath ([string](Get-DesktopWallpaperPath)) $script:SelFullPath
        $isL = Test-SamePath ([string]$script:LastLockWall) $script:SelFullPath
        if ($isD -and $isL) { $t = '✓ 正在用作桌面 + 锁屏壁纸' }
        elseif ($isD) { $t = '✓ 正在用作桌面壁纸' }
        elseif ($isL) { $t = '✓ 正在用作锁屏壁纸' }
    }
    if ($t) { $lblWallNow.Text = $t }
    $lblWallNow.Visible = [bool]($t -and ($wallPanel.ClientSize.Height -ge 600))
}

function Update-WallStatus([string]$notice = '') {
    if ($script:Mode -ne 'wall') { return }
    $d = Get-ShortWallName (Get-DesktopWallpaperPath)
    $l = Get-ShortWallName (Get-LockWallpaperPath)
    if ($notice) {
        $status.ForeColor = $C_Green
        $status.Text = ('✓ ' + $notice + '  ｜  桌面：' + $d + '  ·  锁屏：' + $l)
    }
    else {
        $status.ForeColor = $C_Green
        $status.Text = ('● 桌面壁纸：' + $d + '  ｜  锁屏壁纸：' + $l)
    }
}

function Update-WallActions {
    if (-not $script:SelSet) { return }
    $cat = [string]$script:SelSet.Cat
    if ($cat -eq 'D') {
        $btnSetDesktop.Visible = $true
        $btnSetDesktop.Text = '设为桌面壁纸'
        $btnSetLock.Visible = $false
        $btnSetBoth.Visible = $false
        $btnWallRandom.Visible = $true
        $btnWallRandom.Text = '随机一张设为桌面'
        $btnOpenSetFolder.Visible = $true
        try { if ($wallActions.Height -ne 112) { $wallActions.Height = 112 } } catch { }
    }
    elseif ($cat -eq 'P') {
        $btnSetDesktop.Visible = $false
        $btnSetLock.Visible = $true
        $btnSetLock.Text = '设为锁屏壁纸'
        $btnSetBoth.Visible = $false
        $btnWallRandom.Visible = $true
        $btnWallRandom.Text = '随机一张设为锁屏'
        $btnOpenSetFolder.Visible = $true
        try { if ($wallActions.Height -ne 112) { $wallActions.Height = 112 } } catch { }
    }
    else {
        $btnSetDesktop.Visible = $true
        $btnSetDesktop.Text = '设为桌面壁纸'
        $btnSetLock.Visible = $true
        $btnSetLock.Text = '设为锁屏壁纸'
        $btnSetBoth.Visible = $true
        $btnWallRandom.Visible = $true
        $btnWallRandom.Text = '随机一张设为桌面'
        $btnOpenSetFolder.Visible = $true
        try { if ($wallActions.Height -ne 152) { $wallActions.Height = 152 } } catch { }
    }
    try { Set-WallLayout } catch { }
}

function Show-WallFile {
    if (-not $script:SelSet) { return }
    $files = $script:SelSet.Files
    if ($files.Count -eq 0) { return }
    if ($script:SelIndex -lt 0) { $script:SelIndex = $files.Count - 1 }
    if ($script:SelIndex -ge $files.Count) { $script:SelIndex = 0 }
    $file = $files[$script:SelIndex]
    $full = Join-Path $WallpaperLib (Join-Path $script:SelSet.Dir $file)
    $script:SelFullPath = $full
    $old = $wallPreview.Image
    $wallPreview.Image = $null
    if ($old) { try { $old.Dispose() } catch { } }
    $img = Load-Bitmap $full
    if ($img) { $wallPreview.Image = $img }
    $lblWallTitle.Text = ($script:SelSet.Id + ' · ' + $script:SelSet.ShortTitle)
    $lblWallMeta.Text = ($script:SelSet.CatName + '  ·  ' + $files.Count + ' 张  ·  ' + $script:SelSet.MaxW + '×' + $script:SelSet.MaxH + '  ·  ' + $file)
    $lblWallSrc.Text = ('来源：' + $script:SelSet.Origin)
    $lblImgIdx.Text = ('第 ' + ($script:SelIndex + 1) + ' / ' + $files.Count + ' 张')
    Update-WallActions
    Update-WallNowPill
}

function Select-WallSet([string]$sid, [string]$file = '') {
    $set = $null
    foreach ($s in $script:WallSets) { if ($s.Id -eq $sid) { $set = $s; break } }
    if (-not $set) { return }
    $same = ($script:SelSid -eq $sid)
    $script:SelSet = $set
    if (-not ($set.PSObject.Properties.Name -contains 'ShortTitle')) {
        $set | Add-Member -NotePropertyName ShortTitle -NotePropertyValue (Get-WallShortTitle $set)
    }
    $script:SelSid = $sid
    if ($file) {
        $fi = [Array]::IndexOf([string[]]$set.Files, $file)
        if ($fi -ge 0) { $script:SelIndex = $fi }
        else { $script:SelIndex = 0 }
    }
    elseif (-not $same) {
        $ci = [Array]::IndexOf([string[]]$set.Files, $set.CoverFile)
        if ($ci -lt 0) { $ci = 0 }
        $script:SelIndex = $ci
    }
    foreach ($c in $script:WallCards) {
        if ($c.Id -eq $sid) {
            Set-CardVisual $c.Panel 'current'
            $c.TitleLabel.ForeColor = $C_AccentDark
        }
        else {
            Set-CardVisual $c.Panel 'normal'
            $c.TitleLabel.ForeColor = $C_Text
        }
    }
    Show-WallFile
}

function Invoke-WallAction([string]$kind) {
    if (-not $script:SelFullPath -or -not (Test-Path -LiteralPath $script:SelFullPath)) {
        $status.ForeColor = $C_Red
        $status.Text = '请先在左侧选择一套壁纸。'
        return
    }
    try {
        $status.ForeColor = $C_Amber
        $status.Text = '正在设置壁纸，请稍候…'
        [System.Windows.Forms.Application]::DoEvents()
        $label = $script:SelSet.Id + ' / ' + $script:SelSet.Files[$script:SelIndex]
        if ($kind -eq 'desktop' -or $kind -eq 'both') { Set-DesktopWallpaper $script:SelFullPath }
        if ($kind -eq 'lock' -or $kind -eq 'both') {
            [void](Set-LockScreenWallpaper $script:SelFullPath)
            Save-LockWallState $script:SelFullPath
        }
        $msg = '已设为桌面壁纸：' + $label
        if ($kind -eq 'lock') { $msg = '已设为锁屏壁纸：' + $label }
        if ($kind -eq 'both') { $msg = '已同时设为桌面和锁屏：' + $label }
        Update-WallStatus $msg
        try { Update-WallUsageBadges; Update-WallNowPill } catch { }
    }
    catch {
        $status.ForeColor = $C_Red
        $status.Text = ('设置失败：' + $_.Exception.Message)
    }
}

function Invoke-WallRandom {
    $vis = @($script:WallCards | Where-Object { $_.Panel.Visible })
    if ($vis.Count -eq 0) { $vis = @($script:WallCards) }
    if ($vis.Count -eq 0) { return }
    $pick = $vis[(Get-Random -Minimum 0 -Maximum $vis.Count)]
    $files = $pick.Files
    $f = $files[(Get-Random -Minimum 0 -Maximum $files.Count)]
    Select-WallSet $pick.Id $f
    $kind = 'desktop'
    if ([string]$pick.Cat -eq 'P') { $kind = 'lock' }
    Invoke-WallAction $kind
}

function Update-WallFilter {
    $q = if ($script:PhActive) { '' } else { $txtSearch.Text.Trim().ToLower() }
    $shown = 0; $shownImgs = 0; $firstVis = $null; $selVis = $false
    $f = [string]$script:WallFilter
    foreach ($c in $script:WallCards) {
        $ok = $true
        if ($f -eq 'D' -or $f -eq 'P' -or $f -eq 'L') { if ([string]$c.Cat -ne $f) { $ok = $false } }
        elseif ($f -eq 'HD') { if ([string]$c.Cat -ne 'D' -and [string]$c.Cat -ne 'P') { $ok = $false } }
        if ($ok -and $q -ne '') {
            $hay = ($c.Id + ' ' + $c.Title + ' ' + $c.CatName + ' ' + $c.Origin).ToLower()
            if (-not $hay.Contains($q)) { $ok = $false }
        }
        $c.Panel.Visible = $ok
        if ($ok) {
            $shown++; $shownImgs += $c.Files.Count
            if (-not $firstVis) { $firstVis = $c }
            if ($script:SelSid -and $c.Id -eq $script:SelSid) { $selVis = $true }
        }
    }
    $lblCount.Text = ('显示 ' + $shown + ' / ' + $script:WallSets.Count + ' 套 · ' + $shownImgs + ' 张')
    if ($shown -eq 0 -and $script:Mode -eq 'wall') { Show-EmptyState '没有找到匹配的壁纸，试试其它关键词或切换分类' }
    elseif ($script:Mode -eq 'wall') { $lblEmpty.Visible = $false }
    $wallGrid.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
    if ($script:Mode -eq 'wall' -and $shown -gt 0 -and -not $selVis -and $firstVis) {
        Select-WallSet $firstVis.Id
    }
}

function Add-WallTab([string]$id, [string]$text) {
    $b = New-FilterTab $wallTabs $text $id
    $b.Add_Click({
            param($s, $e)
            $script:WallFilter = [string]$s.Tag
            Update-TabStyles $script:WallTabButtons $script:WallFilter
            Update-WallFilter
        })
    $script:WallTabButtons += $b
}

$script:WallTitleOverrides = @{
    'S002' = '大奉打更人·临安公主'; 'S014' = '时装LOFFICIEL·白裙'; 'S018' = '杂志销量大片'; 'S019' = '内衣大片·轻熟风'
    'S020' = '百变氛围感'; 'S022' = '零基础考表演'; 'S023' = 'T Magazine·玫红西装'; 'S024' = '时装LOFFICIEL·白裙'
    'S027' = '红秀·红色皮衣'; 'S032' = '豹纹老花大片'; 'S033' = '豹纹大片'; 'S037' = '粉色西装·海边'
    'S041' = '黑羽流苏·暗夜天鹅'; 'S043' = '烟熏工作装'; 'S044' = 'Gucci黑西装·背头'; 'S061' = '粉格阔腿裤·俏皮'
    'S073' = 'vivo S70 人像'; 'S078' = '星光大赏·浅绿高定'; 'S083' = '星光大赏出发图'; 'S084' = '黑羽流苏裙·暗夜女王'
    'S085' = '黑丝绒红玫瑰'; 'S088' = '棕发·豹纹吊带'; 'S089' = '棕色上衣·公主头'; 'S092' = '戏外宅家日常'
    'S109' = '白衬衫海边'; 'S110' = '粉裙·船桨'
}
foreach ($s in $script:WallSets) {
    if ($s.Id -match '^S(09[3-9]|10[0-8])$' -and $s.Title -match '(DT\d+)') {
        $script:WallTitleOverrides[$s.Id] = ('粉丝相册 ' + $Matches[1])
    }
}
function Get-WallShortTitle($m) {
    if ($script:WallTitleOverrides.ContainsKey($m.Id)) { return [string]$script:WallTitleOverrides[$m.Id] }
    $t = [string]$m.Title
    $t = [regex]::Replace($t, '^(搜索精选|凤凰图集|搜狐图集|堆糖粉丝相册|3G壁纸|亿图4K壁纸)[·:：]', '')
    $t = [regex]::Replace($t, '\s*高清$', '').Trim()
    $t = [regex]::Replace($t, '\s+', '·')
    return $t
}

function New-WallCard($m) {
    $cw = 132; $ch = 170
    $p = New-Object System.Windows.Forms.Panel
    $p.Size = New-Object System.Drawing.Size($cw, $ch)
    $p.Margin = New-Object System.Windows.Forms.Padding(4)
    $p.BackColor = $C_Surface
    $p.Cursor = [System.Windows.Forms.Cursors]::Hand
    $p.Tag = $m.Id
    Set-RoundRegion $p 14
    Add-CardBorder $p 14

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.Size = New-Object System.Drawing.Size(118, 118)
    $pic.Location = New-Object System.Drawing.Point(7, 7)
    $pic.SizeMode = 'Zoom'
    $pic.BackColor = $C_ImageBg
    $pic.Cursor = [System.Windows.Forms.Cursors]::Hand
    $pic.Tag = $m.Id
    Set-RoundRegion $pic 12
    $thumb = Join-Path $WallpaperLib ('00_总览\thumbs\' + $m.Id + '.jpg')
    if (-not (Test-Path -LiteralPath $thumb)) { $thumb = Join-Path $WallpaperLib ('00_总览\covers\' + $m.Id + '.jpg') }
    $img = Load-Bitmap $thumb
    if ($img) { $pic.Image = $img }
    $p.Controls.Add($pic)

    $badge = New-Object System.Windows.Forms.Label
    $badge.Text = ($m.Count.ToString() + '张')
    $badge.Size = New-Object System.Drawing.Size(42, 18)
    $badge.Location = New-Object System.Drawing.Point(70, 6)
    $badge.BackColor = $C_AccentSoft
    $badge.ForeColor = $C_AccentDark
    $badge.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 7.5, [System.Drawing.FontStyle]::Bold)
    $badge.TextAlign = 'MiddleCenter'
    $badge.Cursor = [System.Windows.Forms.Cursors]::Hand
    $badge.Tag = $m.Id
    Set-RoundRegion $badge 9
    $pic.Controls.Add($badge)

    $badgeUse = New-Object System.Windows.Forms.Label
    $badgeUse.Text = ''
    $badgeUse.Size = New-Object System.Drawing.Size(36, 18)
    $badgeUse.Location = New-Object System.Drawing.Point(6, 6)
    $badgeUse.BackColor = $C_Green
    $badgeUse.ForeColor = [System.Drawing.Color]::White
    $badgeUse.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 7.5, [System.Drawing.FontStyle]::Bold)
    $badgeUse.TextAlign = 'MiddleCenter'
    $badgeUse.Visible = $false
    $badgeUse.Cursor = [System.Windows.Forms.Cursors]::Hand
    $badgeUse.Tag = $m.Id
    Set-RoundRegion $badgeUse 9
    $pic.Controls.Add($badgeUse)
    try { $tip.SetToolTip($pic, ('点击查看：' + (Get-WallShortTitle $m))) } catch { }

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = (Get-WallShortTitle $m)
    $lbl.Location = New-Object System.Drawing.Point(8, 128)
    $lbl.Size = New-Object System.Drawing.Size(116, 18)
    $lbl.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 8.5, [System.Drawing.FontStyle]::Bold)
    $lbl.ForeColor = $C_Text
    $lbl.BackColor = [System.Drawing.Color]::Transparent
    $lbl.AutoEllipsis = $true
    $lbl.TextAlign = 'MiddleLeft'
    $lbl.Cursor = [System.Windows.Forms.Cursors]::Hand
    $lbl.Tag = $m.Id
    $p.Controls.Add($lbl)

    $sub = New-Object System.Windows.Forms.Label
    $sub.Text = $m.CatName
    $sub.Location = New-Object System.Drawing.Point(8, 147)
    $sub.Size = New-Object System.Drawing.Size(116, 16)
    $sub.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 7.5)
    $sub.ForeColor = $C_Muted
    $sub.BackColor = [System.Drawing.Color]::Transparent
    $sub.Cursor = [System.Windows.Forms.Cursors]::Hand
    $sub.Tag = $m.Id
    $p.Controls.Add($sub)

    $enterW = {
        param($s, $e)
        $pp = Get-CardPanel $s
        if ($pp -and $pp.Tag -ne $script:SelSid) { Set-CardVisual $pp 'hover' }
    }
    $leaveW = {
        param($s, $e)
        $pp = Get-CardPanel $s
        if ($pp -and $pp.Tag -ne $script:SelSid) { Set-CardVisual $pp 'normal' }
    }
    $clickW = {
        param($s, $e)
        Select-WallSet ([string]$s.Tag)
    }
    foreach ($ctl in @($p, $pic, $lbl, $sub, $badge, $badgeUse)) {
        $ctl.Add_MouseEnter($enterW)
        $ctl.Add_MouseLeave($leaveW)
        $ctl.Add_Click($clickW)
    }
    $wallGrid.Controls.Add($p)
    return [pscustomobject]@{ Id = $m.Id; Cat = $m.Cat; CatName = $m.CatName; Title = $m.Title; ShortTitle = (Get-WallShortTitle $m); Origin = $m.Origin; Dir = $m.Dir; Files = $m.Files; Panel = $p; TitleLabel = $lbl; UsageBadge = $badgeUse }
}

$wallCatCounts = @{}
foreach ($s in $script:WallSets) {
    $k = [string]$s.Cat
    if (-not $wallCatCounts.ContainsKey($k)) { $wallCatCounts[$k] = 0 }
    $wallCatCounts[$k]++
}
$nD = 0; if ($wallCatCounts.ContainsKey('D')) { $nD = $wallCatCounts['D'] }
$nP = 0; if ($wallCatCounts.ContainsKey('P')) { $nP = $wallCatCounts['P'] }
$nL = 0; if ($wallCatCounts.ContainsKey('L')) { $nL = $wallCatCounts['L'] }
Add-WallTab 'D' ('横屏电脑 ' + $nD)
Add-WallTab 'P' ('竖屏手机 ' + $nP)
Add-WallTab 'HD' ('全部高清 ' + ($nD + $nP))
Add-WallTab 'L' ('旧版精选 ' + $nL)
Update-TabStyles $script:WallTabButtons $script:WallFilter

foreach ($s in $script:WallSets) {
    $card = New-WallCard $s
    $script:WallCards.Add($card) | Out-Null
}

function Set-WallLayout {
    $w = $wallPanel.ClientSize.Width
    $h = $wallPanel.ClientSize.Height
    if ($w -lt 200 -or $h -lt 200) { return }
    $lw = [int]($w * 0.60)
    if ($lw -gt 758) { $lw = 758 }
    if ($lw -lt 650) { $lw = 650 }
    if (($w - $lw) -lt 390) { $lw = $w - 390 }
    if ($lw -lt 60) { return }
    $wallLeft.SetBounds(0, 0, $lw, $h)
    $rw = $w - $lw
    $wallRight.SetBounds($lw, 0, $rw, $h)

    $iw = $rw - 48
    if ($iw -lt 240) { $iw = 240 }
    $ph = [int]($iw * 0.74)
    if ($ph -gt 332) { $ph = 332 }
    if ($ph -lt 200) { $ph = 200 }
    $wallPreview.SetBounds(24, 18, $iw, $ph)
    Set-RoundRegion $wallPreview 16

    $ty = 18 + $ph + 12
    $lblWallTitle.SetBounds(24, $ty, $iw, 30)
    $lblWallMeta.SetBounds(24, $ty + 32, $iw, 22)
    $lblWallSrc.SetBounds(24, $ty + 54, $iw, 20)
    $lblWallHint.SetBounds(24, $ty + 76, $iw, 20)
    $navY = $ty + 102
    $btnPrevImg.SetBounds(24, $navY, 104, 32)
    $btnNextImg.SetBounds(24 + $iw - 104, $navY, 104, 32)
    $lblImgIdx.SetBounds(24 + 104, $navY, $iw - 208, 32)

    $bw = [int](($iw - 10) / 2)
    if ($btnSetBoth.Visible) {
        $btnSetDesktop.SetBounds(24, 14, $bw, 40)
        $btnSetLock.SetBounds(24 + $bw + 10, 14, $bw, 40)
        $btnSetBoth.SetBounds(24, 62, $iw, 36)
        $btnWallRandom.SetBounds(24, 108, $bw, 32)
        $btnOpenSetFolder.SetBounds(24 + $bw + 10, 108, $bw, 32)
    }
    elseif ($btnSetDesktop.Visible -or $btnSetLock.Visible) {
        if ($btnSetDesktop.Visible) { $btnSetDesktop.SetBounds(24, 14, $iw, 40) }
        else { $btnSetLock.SetBounds(24, 14, $iw, 40) }
        $btnWallRandom.SetBounds(24, 64, $bw, 34)
        $btnOpenSetFolder.SetBounds(24 + $bw + 10, 64, $bw, 34)
    }
    foreach ($rb in @($btnPrevImg, $btnNextImg, $btnSetDesktop, $btnSetLock, $btnSetBoth, $btnWallRandom, $btnOpenSetFolder)) {
        if ($rb.Visible) { Set-RoundRegion $rb ([int]($rb.Height / 2)) }
    }
    $lblWallNow.SetBounds(24, $navY + 46, $iw, 30)
    Set-RoundRegion $lblWallNow 15
    $lblWallHint.Visible = ($h -ge 560)
    try { Update-WallNowPill } catch { }
}
$wallPanel.Add_Resize({ try { Set-WallLayout } catch { } })

function Reset-SearchBox {
    $script:PhActive = $true
    $txtSearch.ForeColor = $C_Muted
    $txtSearch.Text = $script:PhText
    $btnClearSearch.Visible = $false
}
function Set-Mode([string]$m) {
    $script:Mode = $m
    $isWall = ($m -eq 'wall')
    $content.Visible = -not $isWall
    $wallPanel.Visible = $isWall
    if ($isWall) { $wallPanel.BringToFront(); Set-WallLayout } else { $content.BringToFront() }
    $tabs.Visible = -not $isWall
    $wallTabs.Visible = $isWall
    if ($isWall) {
        Set-ButtonStyle $btnModeIcons 'tab'
        Set-ButtonStyle $btnModeWall 'primary'
        Reset-SearchBox
        Update-WallFilter
        if (-not $script:SelSid -and $script:WallSets.Count -gt 0) { Select-WallSet $script:WallSets[0].Id }
        Update-WallStatus
        try { Update-WallUsageBadges } catch { }
    }
    else {
        Set-ButtonStyle $btnModeIcons 'primary'
        Set-ButtonStyle $btnModeWall 'tab'
        Reset-SearchBox
        Update-Filter
        Update-CurrentUI
    }
}

# Events
$txtSearch.Add_TextChanged({
        if ($script:PhActive) {
            if ($txtSearch.Text -ne $script:PhText) {
                $script:PhActive = $false
                $txtSearch.ForeColor = $C_Text
            }
            else { $btnClearSearch.Visible = $false; return }
        }
        $btnClearSearch.Visible = ($txtSearch.Text.Length -gt 0)
        if ($script:Mode -eq 'wall') { Update-WallFilter } else { Update-Filter }
    })
$btnClearSearch.Add_Click({
        Reset-SearchBox
        if ($script:Mode -eq 'wall') { Update-WallFilter } else { Update-Filter }
        $txtSearch.Focus()
        $txtSearch.SelectAll()
    })
$btnRandom.Add_Click({
        if ($script:Mode -eq 'wall') { Invoke-WallRandom; return }
        $vis = @($script:CardPanels | Where-Object { $_.Panel.Visible -and $_.Id -ne $DefaultStyle })
        if ($vis.Count -eq 0) { $vis = @($script:CardPanels | Where-Object { $_.Id -ne $DefaultStyle }) }
        $pick = $vis[(Get-Random -Minimum 0 -Maximum $vis.Count)]
        Invoke-Apply $pick.Id
    })
$btnWallDir.Add_Click({ if (Test-Path -LiteralPath $WallpaperLib) { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $WallpaperLib + '"') } })
$btnPacks.Add_Click({ Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $Root + '"') })
$btnModeIcons.Add_Click({ Set-Mode 'icons' })
$btnModeWall.Add_Click({ Set-Mode 'wall' })
$btnSetDesktop.Add_Click({ Invoke-WallAction 'desktop' })
$btnSetLock.Add_Click({ Invoke-WallAction 'lock' })
$btnSetBoth.Add_Click({ Invoke-WallAction 'both' })
$btnWallRandom.Add_Click({ Invoke-WallRandom })
$btnOpenSetFolder.Add_Click({
        if ($script:SelSet) {
            $d = Join-Path $WallpaperLib $script:SelSet.Dir
            if (Test-Path -LiteralPath $d) { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $d + '"'); return }
        }
        if (Test-Path -LiteralPath $WallpaperLib) { Start-Process explorer.exe $WallpaperLib }
    })
$btnPrevImg.Add_Click({
        if ($script:SelSet) { $script:SelIndex--; Show-WallFile }
    })
$btnNextImg.Add_Click({
        if ($script:SelSet) { $script:SelIndex++; Show-WallFile }
    })
$wallPreview.Add_Click({
        if ($script:SelFullPath -and (Test-Path -LiteralPath $script:SelFullPath)) { Start-Process -FilePath $script:SelFullPath }
    })
$form.Add_KeyDown({
        param($s, $e)
        if ($e.Control -and $e.KeyCode -eq [System.Windows.Forms.Keys]::F) {
            $txtSearch.Focus(); $txtSearch.SelectAll(); $e.SuppressKeyPress = $true
        }
        elseif ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) { $form.Close() }
        elseif ($e.KeyCode -eq [System.Windows.Forms.Keys]::F5) { $btnRandom.PerformClick(); $e.SuppressKeyPress = $true }
        elseif ($script:Mode -eq 'wall' -and $e.KeyCode -eq [System.Windows.Forms.Keys]::Left -and -not $txtSearch.Focused) {
            if ($script:SelSet) { $script:SelIndex--; Show-WallFile }; $e.SuppressKeyPress = $true
        }
        elseif ($script:Mode -eq 'wall' -and $e.KeyCode -eq [System.Windows.Forms.Keys]::Right -and -not $txtSearch.Focused) {
            if ($script:SelSet) { $script:SelIndex++; Show-WallFile }; $e.SuppressKeyPress = $true
        }
    })
$form.Add_Resize({
        try {
            if ($script:Mode -eq 'wall') { Set-WallLayout }
            if ($lblEmpty.Visible) {
                if ($script:Mode -eq 'wall') { $lblEmpty.SetBounds($wallPanel.Left, $wallPanel.Top + 150, [Math]::Max(200, $wallLeft.Width), 34) }
                else { $lblEmpty.SetBounds($content.Left, $content.Top + 150, $content.Width, 34) }
            }
        }
        catch { }
    })

$script:SnapshotPath = $Snapshot
$script:SnapMode = $SnapMode
$script:SnapSet = $SnapSet
$script:SnapFilter = $SnapFilter
$form.Add_Shown({
        try {
            $form.Activate()
            if ($script:SnapMode -eq 'wall') {
                Set-Mode 'wall'
                if ($script:SnapFilter) {
                    $script:WallFilter = [string]$script:SnapFilter
                    Update-TabStyles $script:WallTabButtons $script:WallFilter
                    Update-WallFilter
                }
                if ($script:SnapSet) { Select-WallSet $script:SnapSet }
            }
            else { Set-Mode 'icons' }
            [System.Windows.Forms.Application]::DoEvents()
            if ($script:SnapshotPath) {
                try {
                    $form.Refresh()
                    [System.Windows.Forms.Application]::DoEvents()
                    Start-Sleep -Milliseconds 450
                    [System.Windows.Forms.Application]::DoEvents()
                    $w = $form.Width; $h = $form.Height
                    $bmp = New-Object System.Drawing.Bitmap($w, $h)
                    $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $w, $h)))
                    $bmp.Save($script:SnapshotPath, [System.Drawing.Imaging.ImageFormat]::Png)
                    $bmp.Dispose()
                }
                catch {
                    [System.IO.File]::WriteAllText(($script:SnapshotPath + '.err.txt'), $_.Exception.ToString(), [System.Text.Encoding]::UTF8)
                }
                $form.Close()
            }
        }
        catch {
            if ($script:SnapshotPath) { [System.IO.File]::WriteAllText(($script:SnapshotPath + '.err.txt'), $_.Exception.ToString(), [System.Text.Encoding]::UTF8) }
        }
    })
[void]$form.ShowDialog()