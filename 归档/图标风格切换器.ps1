param([string]$Apply = '')

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$PacksRoot = Join-Path $Root 'packs'

$script:PackDefs = @(
    @{ Id = '01_田曦薇古风';   Name = '田曦薇 · 古风';   Desc = '古装剧照：临安公主 / 逐玉 / 卿卿日常 / 子夜归' }
    @{ Id = '03_田曦薇新中式'; Name = '田曦薇 · 新中式'; Desc = '高清新片：青釉礼裙 / 金色国风 / 绿旗袍' }
    @{ Id = '02_田曦薇时尚';   Name = '田曦薇 · 时尚';   Desc = '现代写真：蓝天白衬衫 / 红裙 / 生日帽' }
)
$script:DefaultStyle = '默认'
$script:DefaultName = 'Windows · 默认'
$script:DefaultDesc = '还原系统原版图标（imageres.dll）'

$ClsidMap = [ordered]@{
    recycle      = '{645FF040-5081-101B-9F08-00AA002F954E}'
    pc           = '{20D04FE0-3AEA-1069-A2D8-08002B30309D}'
    userfiles    = '{59031A47-3F72-44A7-89C5-5595FE6B30EE}'
    network      = '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}'
    controlpanel = '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}'
}
$BaseKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID'
$DriveRoot = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons'

function Resolve-PackDir([string]$id) { return (Join-Path $PacksRoot $id) }

function Apply-Style([string]$id) {
    if ($id -eq $script:DefaultStyle) {
        $sys = Join-Path $env:SystemRoot 'System32\imageres.dll'
        $vals = @{ recycle = '-55'; pc = '-109'; userfiles = '-123'; network = '-25'; controlpanel = '-27' }
        foreach ($k in $ClsidMap.Keys) {
            $key = Join-Path $BaseKey ($ClsidMap[$k] + '\DefaultIcon')
            if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
            Set-ItemProperty -Path $key -Name '(default)' -Value ($sys + ',' + $vals[$k])
            if ($k -eq 'recycle') {
                Set-ItemProperty -Path $key -Name 'empty' -Value ($sys + ',-55')
                Set-ItemProperty -Path $key -Name 'full'  -Value ($sys + ',-54')
            }
        }
        foreach ($d in @('C','D','E')) {
            $dk = Join-Path $DriveRoot $d
            if (Test-Path $dk) { Remove-Item -Path $dk -Recurse -Force -ErrorAction SilentlyContinue }
        }
    } else {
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
                Set-ItemProperty -Path $key -Name 'full'  -Value ($pf + ',0')
            }
        }
        foreach ($d in @('C','D','E')) {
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
    } catch { return '' }
    if (-not $cur) { return '' }
    if ($cur -like '*imageres.dll*') { return $script:DefaultStyle }
    foreach ($p in $script:PackDefs) {
        if ($cur -like ('*' + $p.Id + '*')) { return $p.Id }
    }
    return ''
}

function Get-StyleDisplayName([string]$id) {
    if ($id -eq $script:DefaultStyle) { return $script:DefaultName }
    foreach ($p in $script:PackDefs) { if ($p.Id -eq $id) { return $p.Name } }
    return '未识别的风格'
}

# ---- 命令行模式（用于测试/外部调用） ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    if ($Apply) {
        $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -Apply "' + $Apply + '"'
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $arg -Wait
        exit
    }
    $arg = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $PSCommandPath + '"'
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $arg | Out-Null
    exit
}
if ($Apply) { Apply-Style $Apply; Write-Output ('已切换：' + $Apply); exit 0 }

# ---- GUI ----
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

function New-PreviewBitmap([string]$icoPath, [int]$size) {
    if (-not $icoPath -or -not (Test-Path $icoPath)) { return $null }
    try {
        $icon = New-Object System.Drawing.Icon($icoPath, $size, $size)
        return $icon.ToBitmap()
    } catch { return $null }
}

$form = New-Object System.Windows.Forms.Form
$form.Text = '桌面图标风格切换'
$form.ClientSize = New-Object System.Drawing.Size(500, 590)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = [System.Drawing.Color]::FromArgb(26, 30, 38)
$form.ForeColor = [System.Drawing.Color]::FromArgb(232, 236, 242)
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)

$title = New-Object System.Windows.Forms.Label
$title.Text = '桌面图标风格'
$title.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 17, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = [System.Drawing.Color]::FromArgb(255, 236, 170)
$title.AutoSize = $true
$title.Location = New-Object System.Drawing.Point(22, 14)
$form.Controls.Add($title)

$sub = New-Object System.Windows.Forms.Label
$sub.Text = '点击任一风格即可切换：桌面 5 项 + C / D / E 盘同步更新'
$sub.ForeColor = [System.Drawing.Color]::FromArgb(150, 160, 176)
$sub.AutoSize = $true
$sub.Location = New-Object System.Drawing.Point(24, 54)
$form.Controls.Add($sub)

$status = New-Object System.Windows.Forms.Label
$status.Location = New-Object System.Drawing.Point(24, 82)
$status.Size = New-Object System.Drawing.Size(452, 26)
$status.ForeColor = [System.Drawing.Color]::FromArgb(120, 220, 170)
$form.Controls.Add($status)

$script:y = 116

function Add-StyleButton([string]$id, [string]$name, [string]$desc, [string]$iconPath) {
    $btn = New-Object System.Windows.Forms.Button
    $btn.Tag = $id
    $btn.Text = ("   " + $name + "`n   " + $desc)
    $btn.Width = 452
    $btn.Height = 84
    $btn.Left = 24
    $btn.Top = $script:y
    $btn.TextAlign = 'MiddleLeft'
    $btn.ImageAlign = 'MiddleLeft'
    $btn.TextImageRelation = 'ImageBeforeText'
    $btn.FlatStyle = 'Flat'
    $btn.BackColor = [System.Drawing.Color]::FromArgb(40, 46, 58)
    $btn.ForeColor = [System.Drawing.Color]::FromArgb(232, 236, 242)
    $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(64, 72, 88)
    $btn.FlatAppearance.BorderSize = 1
    $btn.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(56, 64, 80)
    $btn.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::FromArgb(70, 80, 100)
    $btn.Cursor = [System.Windows.Forms.Cursors]::Hand
    $btn.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)
    $btn.Padding = New-Object System.Windows.Forms.Padding(6, 0, 0, 0)
    if ($iconPath) {
        $img = New-PreviewBitmap $iconPath 52
        if ($img) { $btn.Image = $img }
    }
    $btn.add_Click({
        param($sender, $e)
        $id = [string]$sender.Tag
        $nm = Get-StyleDisplayName $id
        $status.Text = ('正在切换到：' + $nm + ' ...')
        [System.Windows.Forms.Application]::DoEvents()
        try {
            Apply-Style $id
            $status.Text = ('已切换：' + $nm)
        } catch {
            $status.Text = ('切换失败：' + $_.Exception.Message)
        }
    })
    $form.Controls.Add($btn)
    $script:y += 92
}

foreach ($p in $script:PackDefs) {
    Add-StyleButton $p.Id $p.Name $p.Desc (Join-Path (Resolve-PackDir $p.Id) 'recycle-full.ico')
}
Add-StyleButton $script:DefaultStyle $script:DefaultName $script:DefaultDesc ''

$hint = New-Object System.Windows.Forms.Label
$hint.Text = '切换时资源管理器会自动重启刷新（打开的文件夹窗口会关闭）。'
$hint.ForeColor = [System.Drawing.Color]::FromArgb(130, 140, 158)
$hint.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$hint.AutoSize = $true
$hint.Location = New-Object System.Drawing.Point(24, 486)
$form.Controls.Add($hint)

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = '打开图标文件夹'
$btnOpen.Size = New-Object System.Drawing.Size(150, 34)
$btnOpen.Location = New-Object System.Drawing.Point(24, 524)
$btnOpen.FlatStyle = 'Flat'
$btnOpen.BackColor = [System.Drawing.Color]::FromArgb(36, 42, 54)
$btnOpen.ForeColor = [System.Drawing.Color]::FromArgb(210, 218, 230)
$btnOpen.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(64, 72, 88)
$btnOpen.add_Click({ Start-Process explorer.exe $Root })
$form.Controls.Add($btnOpen)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = '关闭'
$btnClose.Size = New-Object System.Drawing.Size(110, 34)
$btnClose.Location = New-Object System.Drawing.Point(366, 524)
$btnClose.FlatStyle = 'Flat'
$btnClose.BackColor = [System.Drawing.Color]::FromArgb(36, 42, 54)
$btnClose.ForeColor = [System.Drawing.Color]::FromArgb(210, 218, 230)
$btnClose.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(64, 72, 88)
$btnClose.add_Click({ $form.Close() })
$form.Controls.Add($btnClose)

$status.Text = ('当前风格：' + (Get-StyleDisplayName (Get-CurrentStyle)))
$form.Add_Shown({ $form.Activate() })
[void]$form.ShowDialog()
