param(
    [string]$Apply = '',
    [switch]$List,
    [string]$Snapshot = '',
    [string]$SnapMode = 'icons',
    [string]$SnapSet = '',
    [string]$SnapFilter = '',
    [string]$WallpaperDir = ''
)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$PacksRoot = Join-Path $Root 'packs'
$ThemesFile = Join-Path $Root 'themes_v2.json'
$script:DriveLetters = @('C', 'D', 'E')

# 用户状态与日志放 LocalAppData（不污染程序目录）；壁纸库优先取「图片\田曦薇壁纸库」已知文件夹，可用环境变量或 -WallpaperDir 覆盖
if ($env:LOCALAPPDATA) { $AppDataDir = Join-Path $env:LOCALAPPDATA 'TianXiweiStyleGallery' }
elseif ($env:APPDATA) { $AppDataDir = Join-Path $env:APPDATA 'TianXiweiStyleGallery' }
else { $AppDataDir = Join-Path $Root 'data' }
$LogFile = Join-Path $AppDataDir 'app.log'
$WallStateFile = Join-Path $AppDataDir 'wall_state.json'
$LegacyWallStateFile = Join-Path $Root 'wall_state.json'

function Write-AppLog([string]$level, [string]$msg) {
    try {
        $dir = Split-Path -Parent $script:LogFile
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $fi = Get-Item -LiteralPath $script:LogFile -ErrorAction SilentlyContinue
        if ($fi -and $fi.Length -gt 262144) {
            $old = $script:LogFile + '.old'
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
            Move-Item -LiteralPath $script:LogFile -Destination $old -Force -ErrorAction SilentlyContinue
        }
        $line = '[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '] [' + $level + '] ' + (([string]$msg) -replace '\r?\n', ' | ') + "`n"
        [System.IO.File]::AppendAllText($script:LogFile, $line, (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { }
}

function Resolve-WallpaperLib([string]$explicit) {
    if ($explicit) { return [System.IO.Path]::GetFullPath($explicit) }
    if ($env:TXW_WALLPAPER_LIB) { return [System.IO.Path]::GetFullPath($env:TXW_WALLPAPER_LIB) }
    $pics = ''
    try { $pics = [Environment]::GetFolderPath('MyPictures') } catch { }
    if ($pics) {
        $cand = Join-Path $pics '田曦薇壁纸库'
        if (Test-Path -LiteralPath (Join-Path $cand '00_总览\壁纸库清单.json')) { return $cand }
    }
    if ($env:USERPROFILE) {
        $cand2 = Join-Path $env:USERPROFILE 'Pictures\田曦薇壁纸库'
        if (Test-Path -LiteralPath (Join-Path $cand2 '00_总览\壁纸库清单.json')) { return $cand2 }
    }
    if ($pics) { return (Join-Path $pics '田曦薇壁纸库') }
    return (Join-Path $Root '田曦薇壁纸库')
}
$WallpaperLib = Resolve-WallpaperLib $WallpaperDir

function Open-InExplorer([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $false }
    try {
        Start-Process -FilePath 'explorer.exe' -ArgumentList ('"' + $path + '"')
        return $true
    }
    catch {
        Write-AppLog 'WARN' ('打开文件夹失败：' + $path + '：' + $_.Exception.Message)
        return $false
    }
}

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
if ($script:PackDefs.Count -eq 0) {
    Write-AppLog 'ERROR' "找不到主题清单：$ThemesFile"
    throw "找不到主题清单：$ThemesFile"
}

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
foreach ($stateFile in @($WallStateFile, $LegacyWallStateFile)) {
    if (-not (Test-Path -LiteralPath $stateFile)) { continue }
    try {
        $ws = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:LastLockWall = [string]$ws.lock
        if ($script:LastLockWall) { break }
    }
    catch { Write-AppLog 'WARN' ('读取壁纸状态失败：' + $stateFile + '：' + $_.Exception.Message) }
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
        foreach ($d in $script:DriveLetters) {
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
        foreach ($d in $script:DriveLetters) {
            $dk = Join-Path $DriveRoot ($d + '\DefaultIcon')
            if (-not (Test-Path $dk)) { New-Item -Path $dk -Force | Out-Null }
            $p = Join-Path $dir ('drive-' + $d.ToLower() + '.ico')
            Set-ItemProperty -Path $dk -Name '(default)' -Value ($p + ',0')
        }
    }
    & "$env:SystemRoot\System32\ie4uinit.exe" -show 2>$null
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    # 轮询等待旧的资源管理器退出（最多 1.5s），替代固定 sleep
    $deadline = (Get-Date).AddMilliseconds(1500)
    while ((Get-Date) -lt $deadline -and (Get-Process explorer -ErrorAction SilentlyContinue)) {
        Start-Sleep -Milliseconds 80
    }
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    # 轮询等待新的资源管理器起来（最多 3s），再留 0.6s 让任务栏完成首次绘制
    $deadline = (Get-Date).AddMilliseconds(3000)
    while ((Get-Date) -lt $deadline -and -not (Get-Process explorer -ErrorAction SilentlyContinue)) {
        Start-Sleep -Milliseconds 80
    }
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) {
        Write-AppLog 'WARN' ('应用风格 ' + $id + ' 后 3 秒内未检测到资源管理器重启，继续执行')
    }
    Start-Sleep -Milliseconds 600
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

# 参数校验：提权拼接命令行前先拒绝引号/换行等危险字符，避免参数注入或错误放大
if ($Apply -and $Apply -match '["\r\n]') { throw '参数 -Apply 包含非法字符（引号或换行）' }
if ($Snapshot -and $Apply) { throw '参数 -Snapshot 与 -Apply 不能同时使用' }
if ($SnapMode -notmatch '^(icons|wall)$') { throw '参数 -SnapMode 只能是 icons 或 wall' }
if ($SnapFilter -and $SnapFilter -notmatch '^(ALL|D|P|HD|L)$') { throw '参数 -SnapFilter 只能是 ALL / D / P / HD / L' }
if ($SnapSet -and $SnapSet -notmatch '^[A-Za-z0-9_-]+$') { throw '参数 -SnapSet 只能是字母、数字、下划线或连字符' }
if ($WallpaperDir -and $WallpaperDir -match '["\r\n]') { throw '参数 -WallpaperDir 包含非法字符（引号或换行）' }

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    if ($Apply) {
        $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -Apply "' + $Apply + '"'
        $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $arg -Wait -PassThru
        if ($p) { exit $p.ExitCode }
        exit 1
    }
    # -Snapshot 是只读开发/预览功能，不提权，避免非管理员环境下弹 UAC 或丢失参数；常规 GUI 启动仍按需提权
    if (-not $Snapshot) {
        $extra = ''
        if ($SnapMode -and $SnapMode -ne 'icons') { $extra += (' -SnapMode ' + $SnapMode) }
        if ($SnapSet) { $extra += (' -SnapSet "' + $SnapSet + '"') }
        if ($SnapFilter) { $extra += (' -SnapFilter "' + $SnapFilter + '"') }
        if ($WallpaperDir) { $extra += (' -WallpaperDir "' + $WallpaperDir + '"') }
        $arg = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $PSCommandPath + '"' + $extra
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $arg | Out-Null
        exit
    }
}
if ($Apply) {
    $rid = Resolve-StyleId $Apply
    Apply-Style $rid
    Write-AppLog 'INFO' ('命令行切换图标风格：' + $rid)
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
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
}
'@
}
# 声明进程级 DPI 感知（Windows Vista+）：避免 125%/150%/200% 缩放下被系统位图拉伸导致文字发虚
try { [void][TxwNative]::SetProcessDPIAware() } catch { }
$script:DpiScale = 1.0
try {
    $dpiGraphics = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $dpiX = [double]$dpiGraphics.DpiX
    $dpiGraphics.Dispose()
    if ($dpiX -ge 96 -and $dpiX -le 384) { $script:DpiScale = [Math]::Round($dpiX / 96.0, 2) }
}
catch { $script:DpiScale = 1.0 }
if ($script:DpiScale -lt 1.0) { $script:DpiScale = 1.0 }
function Get-DpiPx([double]$v) { return [int][Math]::Round($v * $script:DpiScale) }
function New-DpiPoint([double]$x, [double]$y) { return (New-Object System.Drawing.Point((Get-DpiPx $x), (Get-DpiPx $y))) }
function New-DpiSize([double]$w, [double]$h) {
    $sw = Get-DpiPx $w; $sh = Get-DpiPx $h
    if ($sw -lt 1) { $sw = 1 }
    if ($sh -lt 1) { $sh = 1 }
    return (New-Object System.Drawing.Size($sw, $sh))
}
function New-DpiPadding([double]$l, [double]$t, [double]$r, [double]$b) {
    return (New-Object System.Windows.Forms.Padding((Get-DpiPx $l), (Get-DpiPx $t), (Get-DpiPx $r), (Get-DpiPx $b)))
}
[System.Windows.Forms.Application]::EnableVisualStyles()

function Load-Bitmap([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $null }
    $ms = $null; $img = $null; $bmp = $null
    try {
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $ms = New-Object System.IO.MemoryStream(, $bytes)
        $img = [System.Drawing.Image]::FromStream($ms)
        $bmp = New-Object System.Drawing.Bitmap($img)
        return $bmp
    }
    catch {
        if ($bmp) { try { $bmp.Dispose() } catch { } }
        return $null
    }
    finally {
        if ($img) { try { $img.Dispose() } catch { } }
        if ($ms) { try { $ms.Dispose() } catch { } }
    }
}

# 壁纸预览：按显示区域尺寸解码 + 小容量 LRU 缓存，避免每次选图都完整解码 4K 原图
$script:PreviewCache = New-Object System.Collections.Specialized.OrderedDictionary
$script:PreviewCacheMax = 16
function Get-PreviewBitmap([string]$path, [int]$maxW, [int]$maxH) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $null }
    if ($maxW -lt 16) { $maxW = Get-DpiPx 404 }
    if ($maxH -lt 16) { $maxH = Get-DpiPx 332 }
    $key = $path + '|' + $maxW + 'x' + $maxH
    if ($script:PreviewCache.Contains($key)) {
        $hit = $script:PreviewCache[$key]
        $script:PreviewCache.Remove($key)
        $script:PreviewCache.Add($key, $hit)   # 移到队尾：最近使用
        return $hit
    }
    $ms = $null; $img = $null; $bmp = $null; $g = $null; $ia = $null
    try {
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $ms = New-Object System.IO.MemoryStream(, $bytes)
        $img = [System.Drawing.Image]::FromStream($ms)
        $iw = $img.Width; $ih = $img.Height
        if ($iw -le 0 -or $ih -le 0) { throw 'invalid image size' }
        $scale = [Math]::Min(1.0, [Math]::Min(($maxW / $iw), ($maxH / $ih)))
        $nw = [int][Math]::Max(1, [Math]::Round($iw * $scale))
        $nh = [int][Math]::Max(1, [Math]::Round($ih * $scale))
        $bmp = New-Object System.Drawing.Bitmap($nw, $nh, [System.Drawing.Imaging.PixelFormat]::Format32bppPArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        # HighQualityBilinear + TileFlipXY/SourceCopy 吞吐约为 HighQualityBicubic 的 1.5 倍，4K→预览框缩小肉眼看不出差别
        $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighSpeed
        $ia = New-Object System.Drawing.Imaging.ImageAttributes
        $ia.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
        $destRect = New-Object System.Drawing.Rectangle(0, 0, $nw, $nh)
        $g.DrawImage($img, $destRect, 0, 0, $iw, $ih, [System.Drawing.GraphicsUnit]::Pixel, $ia)
        $ia.Dispose(); $ia = $null
        $g.Dispose(); $g = $null
        $img.Dispose(); $img = $null
        $ms.Dispose(); $ms = $null
        $script:PreviewCache.Add($key, $bmp)
        while ($script:PreviewCache.Count -gt $script:PreviewCacheMax) {
            # 注意：PowerShell 5.1 下 $od.Keys[0] 会把整个 Keys 集合当成一个对象返回，必须先转数组再取首项
            $oldKey = [string](@($script:PreviewCache.Keys)[0])
            $oldBmp = $script:PreviewCache[$oldKey]
            $script:PreviewCache.Remove($oldKey)
            if ($oldBmp -and -not [object]::ReferenceEquals($oldBmp, $wallPreview.Image)) { try { $oldBmp.Dispose() } catch { } }
        }
        return $bmp
    }
    catch {
        if ($ia) { try { $ia.Dispose() } catch { } }
        if ($g) { try { $g.Dispose() } catch { } }
        if ($img) { try { $img.Dispose() } catch { } }
        if ($ms) { try { $ms.Dispose() } catch { } }
        if ($bmp) { try { $bmp.Dispose() } catch { } }
        return $null
    }
}
function Get-PointerIn($ctrl) {
    try {
        if (-not $ctrl) { return $false }
        $r = $ctrl.RectangleToScreen($ctrl.ClientRectangle)
        return $r.Contains([System.Windows.Forms.Cursor]::Position)
    }
    catch { return $false }
}

function Set-RoundRegion($ctrl, [int]$radius) {
    try {
        $w = [single]$ctrl.Width; $h = [single]$ctrl.Height
        if ($w -lt 2 -or $h -lt 2) { return }
        # 尺寸与圆角都没变时直接复用旧 Region，避免每次布局/悬停都重建 GraphicsPath
        # 注意：.NET 控件需要先用 Add-Member 挂 NoteProperty，直接 $ctrl.RoundKey = ... 在 PS 5.1 会抛异常
        if ($null -eq $ctrl.RoundKey) { $ctrl | Add-Member -MemberType NoteProperty -Name RoundKey -Value '' -Force }
        $key = ('{0}x{1}r{2}' -f $w, $h, $radius)
        if ($ctrl.Region -and ([string]$ctrl.RoundKey) -eq $key) { return }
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
        $ctrl.RoundKey = $key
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
$C_SearchBorder = [System.Drawing.Color]::FromArgb(228, 214, 209)

# 字体缓存：全局复用同一批 Font 对象，避免上百张卡片重复创建 GDI 字体句柄
$script:FontCache = @{}
function Get-UIFont([single]$size, [System.Drawing.FontStyle]$style = [System.Drawing.FontStyle]::Regular) {
    $k = ('{0}|{1}' -f $size, [int]$style)
    if (-not $script:FontCache.ContainsKey($k)) {
        $script:FontCache[$k] = New-Object System.Drawing.Font('Microsoft YaHei UI', $size, $style)
    }
    return $script:FontCache[$k]
}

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
    $panel | Add-Member -MemberType NoteProperty -Name BorderPath -Value $null -Force
    $panel | Add-Member -MemberType NoteProperty -Name BorderKey -Value '' -Force
    $panel.Add_Paint({
        param($s, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            # 描边路径按面板尺寸缓存，画笔按状态全局复用，避免每次重绘都 new Pen / GraphicsPath
            if (-not $script:CardPens) {
                $penW = [single][Math]::Max(1.0, $script:DpiScale)
                $script:CardPens = @{
                    normal  = New-Object System.Drawing.Pen($C_Border, $penW)
                    hover   = New-Object System.Drawing.Pen($C_BorderHover, $penW)
                    current = New-Object System.Drawing.Pen($C_AccentBorder, $penW)
                }
            }
            $st = [string]$s.UiState
            $pen = $script:CardPens['normal']
            if ($st -eq 'current') { $pen = $script:CardPens['current'] } elseif ($st -eq 'hover') { $pen = $script:CardPens['hover'] }
            $key = ('{0}x{1}r{2}' -f $s.Width, $s.Height, $radius)
            if (([string]$s.BorderKey) -ne $key -or -not $s.BorderPath) {
                $oldPath = $s.BorderPath
                if ($oldPath) { try { $oldPath.Dispose() } catch { } }
                $edge = [single](1.5 * $script:DpiScale)
                $x1 = [single]$s.Width - $edge; $y1 = [single]$s.Height - $edge
                $d = [single][Math]::Max(1.0, ($radius * 2 - $edge))
                $path = New-Object System.Drawing.Drawing2D.GraphicsPath
                $path.AddArc($edge, $edge, $d, $d, 180, 90)
                $path.AddArc($x1 - $d, $edge, $d, $d, 270, 90)
                $path.AddArc($x1 - $d, $y1 - $d, $d, $d, 0, 90)
                $path.AddArc($edge, $y1 - $d, $d, $d, 90, 90)
                $path.CloseFigure()
                $s.BorderPath = $path
                $s.BorderKey = $key
            }
            $g.DrawPath($pen, $s.BorderPath)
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
    $b.Location = New-DpiPoint $x $y
    $b.Size = New-DpiSize $w $h
    $b.FlatStyle = 'Flat'
    $b.TabStop = $false
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Font = Get-UIFont 9.5 ([System.Drawing.FontStyle]::Bold)
    Set-ButtonStyle $b $kind
    Set-RoundRegion $b ([int]($b.Height / 2))
    return $b
}

# ---------- 窗体 ----------
$script:ThemesBuilt = $false
$script:CardPanels = New-Object System.Collections.ArrayList
$script:WallBuilt = $false
$script:WallBuildStarted = $false
$script:WallBuildIndex = 0
$script:CurrentId = Get-CurrentStyle
$script:Filter = 'all'
$script:Applying = $false
$script:Mode = 'icons'

$form = New-Object System.Windows.Forms.Form
$form.Text = '田曦薇 · 风格馆'
$form.ClientSize = New-DpiSize 1260 840
$form.MinimumSize = New-DpiSize 1120 720
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
# 以 96 DPI 逻辑像素计算窗口尺寸，再统一乘以当前 DPI 缩放系数
$waLogicalW = [double]$wa.Width / $script:DpiScale
$waLogicalH = [double]$wa.Height / $script:DpiScale
$fitH = [Math]::Min(840, [Math]::Max(700, $waLogicalH - 50))
$fitW = [Math]::Min(1260, [Math]::Max(1120, $waLogicalW - 60))
$form.ClientSize = New-DpiSize $fitW $fitH
$form.StartPosition = 'CenterScreen'
$form.BackColor = $C_Page
$form.ForeColor = $C_Text
$form.Font = Get-UIFont 9.5
$form.KeyPreview = $true
Set-DoubleBuffered $form
$appIcoPath = Join-Path $Root 'ui_icons\app.ico'
if (Test-Path -LiteralPath $appIcoPath) { try { $form.Icon = New-Object System.Drawing.Icon($appIcoPath) } catch { } }

# ---------- 头部（工具栏：左侧模式切换 / 右侧搜索与工具；应用名称只在窗口标题栏显示） ----------
$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'
$header.Height = Get-DpiPx 112
$header.BackColor = [System.Drawing.Color]::FromArgb(255, 252, 250)
$hbW = Get-DpiPx 1260; $hbH = $header.Height
$hbmp = New-Object System.Drawing.Bitmap($hbW, $hbH)
$hg = [System.Drawing.Graphics]::FromImage($hbmp)
try {
    $hg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $hrect = New-Object System.Drawing.Rectangle(0, 0, $hbW, $hbH)
    $hbrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($hrect, [System.Drawing.Color]::FromArgb(255, 253, 251), [System.Drawing.Color]::FromArgb(255, 244, 246), [System.Drawing.Drawing2D.LinearGradientMode]::Horizontal)
    $hg.FillRectangle($hbrush, $hrect)
    $hbrush.Dispose()
}
finally { $hg.Dispose() }
$header.BackgroundImage = $hbmp
$header.BackgroundImageLayout = 'Stretch'
$form.Controls.Add($header)

# 模式切换：合并为一个胶囊分段控件，左对齐（与下方分类标签左缘对齐）
$segPanel = New-Object System.Windows.Forms.Panel
$segPanel.Location = New-DpiPoint 24 14
$segPanel.Size = New-DpiSize 162 36
$segPanel.BackColor = $C_BeigeSoft
Set-RoundRegion $segPanel (Get-DpiPx 18)
$header.Controls.Add($segPanel)

$btnModeIcons = New-PillButton '图标' 3 3 76 30 'primary'
$btnModeWall = New-PillButton '壁纸' 83 3 76 30 'tab'
$btnModeIcons.Font = Get-UIFont 9.5 ([System.Drawing.FontStyle]::Bold)
$btnModeWall.Font = Get-UIFont 9.5 ([System.Drawing.FontStyle]::Bold)
$segPanel.Controls.AddRange(@($btnModeIcons, $btnModeWall))

# 右侧工具组：搜索框 + 随机 + 壁纸库 / 图标包（统一 8px 间距，右缘对齐 24px 安全边距）
$searchBox = New-Object System.Windows.Forms.Panel
$searchBox.Location = New-DpiPoint 780 16
$searchBox.Size = New-DpiSize 240 32
$searchBox.BackColor = $C_SearchBorder
$searchBox.Anchor = 'Top, Right'
Set-RoundRegion $searchBox (Get-DpiPx 16)
$header.Controls.Add($searchBox)

$searchInner = New-Object System.Windows.Forms.Panel
$searchInner.Location = New-DpiPoint 1 1
$searchInner.Size = New-DpiSize 238 30
$searchInner.BackColor = $C_Surface
Set-RoundRegion $searchInner (Get-DpiPx 15)
$searchBox.Controls.Add($searchInner)

$searchIcon = New-Object System.Windows.Forms.PictureBox
$searchIcon.Location = New-DpiPoint 11 7
$searchIcon.Size = New-DpiSize 16 16
$searchIcon.BackColor = [System.Drawing.Color]::Transparent
$searchIcon.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
$si = Load-Bitmap (Join-Path $Root 'ui_icons\search.png')
if ($si) { $searchIcon.Image = $si }
$searchInner.Controls.Add($searchIcon)

$txtSearch = New-Object System.Windows.Forms.TextBox
$txtSearch.Location = New-DpiPoint 33 4
$txtSearch.Size = New-DpiSize 172 22
$txtSearch.BackColor = $C_Surface
$txtSearch.ForeColor = $C_Text
$txtSearch.BorderStyle = 'None'
$txtSearch.Font = Get-UIFont 9.5
$searchInner.Controls.Add($txtSearch)

$btnClearSearch = New-Object System.Windows.Forms.Button
$btnClearSearch.Text = '×'
$btnClearSearch.Location = New-DpiPoint 210 5
$btnClearSearch.Size = New-DpiSize 20 20
$btnClearSearch.FlatStyle = 'Flat'
$btnClearSearch.TabStop = $false
$btnClearSearch.Cursor = [System.Windows.Forms.Cursors]::Hand
$btnClearSearch.BackColor = $C_Surface
$btnClearSearch.ForeColor = $C_Muted
$btnClearSearch.Font = Get-UIFont 11 ([System.Drawing.FontStyle]::Bold)
$btnClearSearch.FlatAppearance.BorderSize = 0
$btnClearSearch.FlatAppearance.MouseOverBackColor = $C_AccentSoft
$btnClearSearch.FlatAppearance.MouseDownBackColor = $C_AccentHov
$btnClearSearch.Visible = $false
Set-RoundRegion $btnClearSearch (Get-DpiPx 10)
$searchInner.Controls.Add($btnClearSearch)

$script:PhText = '搜索图标 / 壁纸…'
$script:PhActive = $true
$txtSearch.Text = $script:PhText
$txtSearch.ForeColor = $C_Muted
$searchInner.Add_Click({ $txtSearch.Focus() })
$searchIcon.Add_Click({ $txtSearch.Focus() })
$txtSearch.Add_Enter({
        $searchBox.BackColor = $C_AccentBorder
        if ($script:PhActive) {
            $script:PhActive = $false
            $txtSearch.Text = ''
            $txtSearch.ForeColor = $C_Text
        }
    })
$txtSearch.Add_Leave({
        $searchBox.BackColor = $C_SearchBorder
        if ($txtSearch.Text.Trim().Length -eq 0) {
            $script:PhActive = $true
            $txtSearch.Text = $script:PhText
            $txtSearch.ForeColor = $C_Muted
            $btnClearSearch.Visible = $false
        }
    })

$btnRandom = New-PillButton '随机' 1028 16 64 32 'soft'
$btnRandom.Anchor = 'Top, Right'
$btnRandom.Font = Get-UIFont 9.5 ([System.Drawing.FontStyle]::Bold)
$header.Controls.Add($btnRandom)

# 壁纸库 / 图标包：与「随机」同款无图标 soft 胶囊，三个按钮视觉完全一致
$btnWallDir = New-PillButton '壁纸库' 1100 16 64 32 'soft'
$btnPacks = New-PillButton '图标包' 1172 16 64 32 'soft'
$btnWallDir.Anchor = 'Top, Right'
$btnPacks.Anchor = 'Top, Right'
$header.Controls.AddRange(@($btnWallDir, $btnPacks))

$tip = New-Object System.Windows.Forms.ToolTip
$tip.AutoPopDelay = 5000; $tip.InitialDelay = 260; $tip.ReshowDelay = 100; $tip.ShowAlways = $true
$tip.SetToolTip($btnWallDir, '打开壁纸库文件夹')
$tip.SetToolTip($btnPacks, '打开图标包目录')
$tip.SetToolTip($btnRandom, '随机切换（F5）')
$tip.SetToolTip($txtSearch, '搜索图标、风格、妆容或壁纸标题（Ctrl+F / Ctrl+E）')
$tip.SetToolTip($btnClearSearch, '清空搜索（Esc）')

$tabs = New-Object System.Windows.Forms.FlowLayoutPanel
$tabs.Location = New-DpiPoint 24 74
$tabs.Size = New-DpiSize 1212 30
$tabs.BackColor = [System.Drawing.Color]::Transparent
$tabs.WrapContents = $false
$tabs.Anchor = 'Top, Left, Right'
$header.Controls.Add($tabs)

$wallTabs = New-Object System.Windows.Forms.FlowLayoutPanel
$wallTabs.Location = New-DpiPoint 24 74
$wallTabs.Size = New-DpiSize 1212 30
$wallTabs.BackColor = [System.Drawing.Color]::Transparent
$wallTabs.WrapContents = $false
$wallTabs.Anchor = 'Top, Left, Right'
$wallTabs.Visible = $false
$header.Controls.Add($wallTabs)

$headerLine = New-Object System.Windows.Forms.Panel
$headerLine.Dock = 'Bottom'
$headerLine.Height = Get-DpiPx 1
$headerLine.BackColor = $C_Border
$header.Controls.Add($headerLine)

# ---------- 内容区 + 底栏 ----------
$statusBar = New-Object System.Windows.Forms.Panel
$statusBar.Dock = 'Bottom'
$statusBar.Height = Get-DpiPx 34
$statusBar.BackColor = [System.Drawing.Color]::FromArgb(255, 252, 250)
$form.Controls.Add($statusBar)
$statusLine = New-Object System.Windows.Forms.Panel
$statusLine.Dock = 'Top'
$statusLine.Height = Get-DpiPx 1
$statusLine.BackColor = $C_Border
$statusBar.Controls.Add($statusLine)

$status = New-Object System.Windows.Forms.Label
$status.Location = New-DpiPoint 20 8
$status.Size = New-DpiSize 740 20
$status.BackColor = [System.Drawing.Color]::Transparent
$status.ForeColor = $C_Green
$status.Font = Get-UIFont 9
$status.TextAlign = 'MiddleLeft'
$status.AutoEllipsis = $true
$statusBar.Controls.Add($status)

# 底部常驻「素材声明」入口：随时可查看壁纸库版权与个人使用边界
$lblNotice = New-Object System.Windows.Forms.Label
$lblNotice.Text = '素材声明'
$lblNotice.AutoSize = $true
$lblNotice.BackColor = [System.Drawing.Color]::Transparent
$lblNotice.ForeColor = $C_Accent
$lblNotice.Font = Get-UIFont 8.5 ([System.Drawing.FontStyle]::Bold)
$lblNotice.TextAlign = 'MiddleRight'
$lblNotice.Anchor = 'Top, Right'
$lblNotice.Location = New-DpiPoint 950 10
$lblNotice.Cursor = [System.Windows.Forms.Cursors]::Hand
$tip.SetToolTip($lblNotice, '查看壁纸库版权声明与个人使用须知')
$statusBar.Controls.Add($lblNotice)

$lblCount = New-Object System.Windows.Forms.Label
$lblCount.ForeColor = $C_Accent
$lblCount.Font = Get-UIFont 8.5 ([System.Drawing.FontStyle]::Bold)
$lblCount.AutoSize = $false
$lblCount.TextAlign = 'MiddleRight'
$lblCount.BackColor = [System.Drawing.Color]::Transparent
$lblCount.Anchor = 'Top, Right'
$lblCount.Location = New-DpiPoint 1020 8
$lblCount.Size = New-DpiSize 220 20
$statusBar.Controls.Add($lblCount)

$content = New-Object System.Windows.Forms.FlowLayoutPanel
$content.Dock = 'Fill'
$content.BackColor = $C_Page
$content.AutoScroll = $true
$content.WrapContents = $true
$content.FlowDirection = 'LeftToRight'
$content.Padding = New-DpiPadding 30 12 8 14
$form.Controls.Add($content)
Set-DoubleBuffered $content

$wallPanel = New-Object System.Windows.Forms.Panel
$wallPanel.Dock = 'Fill'
$wallPanel.BackColor = $C_Page
$wallPanel.Visible = $false
$form.Controls.Add($wallPanel)
Set-DoubleBuffered $wallPanel

# 空状态卡片（白色圆角卡片 + 玫瑰色短横线 + 标题 + 提示），叠在内容区上方居中
$emptyPanel = New-Object System.Windows.Forms.Panel
$emptyPanel.Size = New-DpiSize 440 112
$emptyPanel.BackColor = $C_Surface
$emptyPanel.Visible = $false
Set-RoundRegion $emptyPanel (Get-DpiPx 20)
Add-CardBorder $emptyPanel (Get-DpiPx 20)
$form.Controls.Add($emptyPanel)

$emptyMark = New-Object System.Windows.Forms.Panel
$emptyMark.Size = New-DpiSize 36 4
$emptyMark.Location = New-DpiPoint 202 16
$emptyMark.BackColor = $C_Accent
Set-RoundRegion $emptyMark (Get-DpiPx 2)
$emptyPanel.Controls.Add($emptyMark)

$lblEmptyTitle = New-Object System.Windows.Forms.Label
$lblEmptyTitle.Location = New-DpiPoint 16 30
$lblEmptyTitle.Size = New-DpiSize 408 30
$lblEmptyTitle.TextAlign = 'MiddleCenter'
$lblEmptyTitle.Font = Get-UIFont 11 ([System.Drawing.FontStyle]::Bold)
$lblEmptyTitle.ForeColor = $C_Text
$lblEmptyTitle.BackColor = [System.Drawing.Color]::Transparent
$emptyPanel.Controls.Add($lblEmptyTitle)

$lblEmptyHint = New-Object System.Windows.Forms.Label
$lblEmptyHint.Location = New-DpiPoint 16 64
$lblEmptyHint.Size = New-DpiSize 408 22
$lblEmptyHint.TextAlign = 'MiddleCenter'
$lblEmptyHint.Font = Get-UIFont 9
$lblEmptyHint.ForeColor = $C_Muted
$lblEmptyHint.BackColor = [System.Drawing.Color]::Transparent
$emptyPanel.Controls.Add($lblEmptyHint)

function Set-EmptyStatePos {
    $minArea = Get-DpiPx 200
    $gap = Get-DpiPx 150
    $edge = Get-DpiPx 8
    if ($script:Mode -eq 'wall') {
        $areaW = [Math]::Max($minArea, $wallLeft.Width)
        $x = $wallPanel.Left + [int](($areaW - $emptyPanel.Width) / 2)
        $y = $wallPanel.Top + $gap
    }
    else {
        $areaW = [Math]::Max($minArea, $content.Width)
        $x = $content.Left + [int](($areaW - $emptyPanel.Width) / 2)
        $y = $content.Top + $gap
    }
    if ($x -lt $edge) { $x = $edge }
    $emptyPanel.Location = New-Object System.Drawing.Point($x, $y)
}
function Show-EmptyState([string]$title, [string]$hint = '') {
    $lblEmptyTitle.Text = $title
    $lblEmptyHint.Text = $hint
    Set-EmptyStatePos
    $emptyPanel.Visible = $true
    $emptyPanel.BringToFront()
}

# ---------- 通用筛选标签 ----------
$script:TabFont = Get-UIFont 9.5 ([System.Drawing.FontStyle]::Bold)
$script:TabButtons = @()
$script:WallTabButtons = @()

function New-FilterTab($parent, [string]$text, [string]$id) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Tag = $id
    $b.Height = Get-DpiPx 30
    # 字号以 pt 保持，MeasureText 已按当前 DPI 返回物理像素，因此只缩放内边距与最小宽度
    $tw = [System.Windows.Forms.TextRenderer]::MeasureText($text, $script:TabFont).Width + (Get-DpiPx 26)
    $minTw = Get-DpiPx 56
    if ($tw -lt $minTw) { $tw = $minTw }
    $b.Width = $tw
    $b.Margin = New-DpiPadding 0 0 7 0
    $b.FlatStyle = 'Flat'
    $b.TabStop = $false
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Font = $script:TabFont
    Set-ButtonStyle $b 'tab'
    Set-RoundRegion $b ([int]($b.Height / 2))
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
        $wantCol = $C_Text
        if ($isCur) { Set-CardVisual $card.Panel 'current'; $wantCol = $C_AccentDark }
        else { Set-CardVisual $card.Panel 'normal' }
        if ($card.NameLabel.ForeColor -ne $wantCol) { $card.NameLabel.ForeColor = $wantCol }
        if ($card.Badge -and -not $card.IsDefault -and ($card.Badge.Visible -ne $isCur)) { $card.Badge.Visible = $isCur }
    }
    $status.ForeColor = $C_Green
    $status.Text = ('● 当前图标：' + (Get-StyleDisplayName $script:CurrentId))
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
        Write-AppLog 'INFO' ('切换图标风格：' + $id)
        Update-CurrentUI
        $status.ForeColor = $C_Green
        $status.Text = ('✓ 已切换：' + $nm)
    }
    catch {
        Write-AppLog 'ERROR' ('切换图标风格失败：' + $id + '：' + $_.Exception.Message)
        $status.ForeColor = $C_Red
        $status.Text = ('切换失败：' + $_.Exception.Message)
    }
    finally { $script:Applying = $false }
}

function Update-Filter {
    $q = if ($script:PhActive) { '' } else { $txtSearch.Text.Trim().ToLower() }
    $shown = 0
    $f = [string]$script:Filter
    $content.SuspendLayout()
    try {
        foreach ($card in $script:CardPanels) {
            $ok = $true
            if ($card.IsDefault) {
                $ok = ($f -eq 'all' -or $f -eq 'default')
                if ($ok -and $q -ne '' -and -not $card.Hay.Contains($q)) { $ok = $false }
            }
            else {
                if ($f -eq 'default') { $ok = $false }
                elseif ($f -ne 'all' -and $card.Cat -ne $f) { $ok = $false }
                if ($ok -and $q -ne '' -and -not $card.Hay.Contains($q)) { $ok = $false }
            }
            if ($card.Panel.Visible -ne $ok) { $card.Panel.Visible = $ok }
            if ($ok) { $shown++ }
        }
    }
    finally { $content.ResumeLayout($true) }
    $lblCount.Text = ('显示 ' + $shown + ' / ' + ($script:PackDefs.Count + 1) + ' 套')
    if ($shown -eq 0 -and $script:Mode -ne 'wall') { Show-EmptyState '没有找到匹配的图标' '换个关键词试试，或点搜索框右侧的 × 清空搜索' }
    elseif ($script:Mode -ne 'wall' -and $emptyPanel.Visible) { $emptyPanel.Visible = $false }
    $content.AutoScrollPosition = New-Object System.Drawing.Point(0, 0)
}

function New-ThemeCard([string]$id, [string]$name, [string]$subText, [string]$cat, [string]$catName, [string]$previewPath) {
    $cardW = Get-DpiPx 220; $cardH = Get-DpiPx 250
    $panel = New-Object System.Windows.Forms.Panel
    $panel.Size = New-Object System.Drawing.Size($cardW, $cardH)
    $panel.Margin = New-DpiPadding 7 7 7 7
    $panel.BackColor = $C_Surface
    $panel.Cursor = [System.Windows.Forms.Cursors]::Hand
    $panel.Tag = $id
    Set-RoundRegion $panel (Get-DpiPx 18)
    Add-CardBorder $panel (Get-DpiPx 18)
    $panel | Add-Member -MemberType NoteProperty -Name NameLabel -Value $null -Force

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.Size = New-DpiSize 192 192
    $pic.Location = New-DpiPoint 14 12
    $pic.SizeMode = 'Zoom'
    $pic.BackColor = $C_ImageBg
    $pic.Cursor = [System.Windows.Forms.Cursors]::Hand
    $pic.Tag = $id
    Set-RoundRegion $pic (Get-DpiPx 15)
    $img = Load-Bitmap ([System.IO.Path]::GetFullPath((Join-Path $PacksRoot $previewPath)))
    if ($img) { $pic.Image = $img }
    $panel.Controls.Add($pic)

    $lblName = New-Object System.Windows.Forms.Label
    $lblName.Text = $name
    $lblName.Location = New-DpiPoint 14 212
    $lblName.Size = New-DpiSize 192 22
    $lblName.Font = Get-UIFont 10 ([System.Drawing.FontStyle]::Bold)
    $lblName.ForeColor = $C_Text
    $lblName.BackColor = [System.Drawing.Color]::Transparent
    $lblName.TextAlign = 'MiddleCenter'
    $lblName.AutoEllipsis = $true
    $lblName.Cursor = [System.Windows.Forms.Cursors]::Hand
    $lblName.Tag = $id
    $panel.Controls.Add($lblName)

    $lblSub = New-Object System.Windows.Forms.Label
    $lblSub.Text = $subText
    $lblSub.Location = New-DpiPoint 14 233
    $lblSub.Size = New-DpiSize 192 16
    $lblSub.Font = Get-UIFont 8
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
        $badge.Size = New-DpiSize 54 20
        $badge.BackColor = $C_Accent
        $badge.ForeColor = [System.Drawing.Color]::White
        $badge.Visible = ($id -eq $script:CurrentId)
    }
    else {
        $badge.Text = '系统'
        $badge.Size = New-DpiSize 40 20
        $badge.BackColor = $C_GrayBadge
        $badge.ForeColor = [System.Drawing.Color]::White
    }
    $badge.Location = New-DpiPoint 8 8
    $badge.Font = Get-UIFont 8 ([System.Drawing.FontStyle]::Bold)
    $badge.TextAlign = 'MiddleCenter'
    $badge.Cursor = [System.Windows.Forms.Cursors]::Hand
    $badge.Tag = $id
    Set-RoundRegion $badge (Get-DpiPx 10)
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
            # 指针只是移到了卡片内的子控件（图片/文字/角标）时不取消悬停，避免卡片闪烁
            if (Get-PointerIn $p) { return }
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
    $isDef = ($id -eq $DefaultStyle)
    $hay = if ($isDef) { 'windows 默认 系统 原版' } else { ($id + ' ' + $name + ' ' + $cat + ' ' + $catName + ' ' + $subText).ToLower() }
    return [pscustomobject]@{ Id = $id; Cat = $cat; CatName = $catName; Name = $name; Desc = $subText; Panel = $panel; Badge = $badge; NameLabel = $lblName; IsDefault = $isDef; Hay = $hay }
}

# 图标卡片按需构建：只有真正进入「图标」模式时才解码 71 张预览图（-SnapMode wall 启动时完全不构建）
function Initialize-ThemeCards {
    if ($script:ThemesBuilt) { return }
    $script:ThemesBuilt = $true
    $sorted = @($script:PackDefs | Sort-Object Cat, @{ Expression = { if ($_.Version -eq '1.0') { 0 } else { 1 } } }, Id)
    foreach ($p in $sorted) {
        if (-not (Test-Path (Join-Path $PacksRoot $p.Preview))) { continue }
        $card = New-ThemeCard $p.Id $p.Name ($p.CatName + ' · 9 枚头像') $p.Cat $p.CatName $p.Preview
        $script:CardPanels.Add($card) | Out-Null
    }
    $defCard = New-ThemeCard $DefaultStyle 'Windows · 默认图标' '系统原版 imageres · 随时还原' 'default' '系统默认' '..\default_preview.png'
    $script:CardPanels.Add($defCard) | Out-Null
}

# ---------- 壁纸模式 ----------
$script:WallFilter = 'ALL'
$script:SelSid = ''
$script:SelIndex = 0
$script:SelFullPath = ''
$script:SelSet = $null
$script:WallCards = New-Object System.Collections.ArrayList
$script:WallTitleOverrides = @{}

$wallLeft = New-Object System.Windows.Forms.Panel
$wallLeft.Location = New-DpiPoint 0 0
$wallLeft.Size = New-DpiSize 758 640
$wallLeft.BackColor = $C_Page
$wallPanel.Controls.Add($wallLeft)

$wallGrid = New-Object System.Windows.Forms.FlowLayoutPanel
$wallGrid.Dock = 'Fill'
$wallGrid.AutoScroll = $true
$wallGrid.WrapContents = $true
$wallGrid.FlowDirection = 'LeftToRight'
$wallGrid.BackColor = $C_Page
$wallGrid.Padding = New-DpiPadding 16 10 0 10
$wallLeft.Controls.Add($wallGrid)
Set-DoubleBuffered $wallGrid

$wallRight = New-Object System.Windows.Forms.Panel
$wallRight.Location = New-DpiPoint 758 0
$wallRight.Size = New-DpiSize 502 640
$wallRight.BackColor = $C_Surface
$wallPanel.Controls.Add($wallRight)

$wallActions = New-Object System.Windows.Forms.Panel
$wallActions.Dock = 'Bottom'
$wallActions.Height = Get-DpiPx 152
$wallActions.BackColor = [System.Drawing.Color]::FromArgb(252, 247, 245)
$wallRight.Controls.Add($wallActions)
$wallActLine = New-Object System.Windows.Forms.Panel
$wallActLine.Dock = 'Top'
$wallActLine.Height = Get-DpiPx 1
$wallActLine.BackColor = $C_Border
$wallActions.Controls.Add($wallActLine)

$wallInfo = New-Object System.Windows.Forms.Panel
$wallInfo.Dock = 'Fill'
$wallInfo.AutoScroll = $true
$wallInfo.BackColor = $C_Surface
$wallRight.Controls.Add($wallInfo)
$wallInfo.BringToFront()

$wallPreview = New-Object System.Windows.Forms.PictureBox
$wallPreview.Location = New-DpiPoint 24 20
$wallPreview.Size = New-DpiSize 404 300
$wallPreview.SizeMode = 'Zoom'
$wallPreview.BackColor = $C_ImageBg
$wallPreview.Cursor = [System.Windows.Forms.Cursors]::Hand
Set-RoundRegion $wallPreview (Get-DpiPx 16)
try { $wallPreview | Add-Member -MemberType NoteProperty -Name PaintPath -Value $null -Force } catch { }
try { $wallPreview | Add-Member -MemberType NoteProperty -Name PaintKey -Value '' -Force } catch { }
$wallPreview.Add_Paint({
        param($s, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            if (-not $script:PreviewPen) { $script:PreviewPen = New-Object System.Drawing.Pen($C_Border, [single][Math]::Max(1.0, $script:DpiScale)) }
            $key = ('{0}x{1}' -f $s.Width, $s.Height)
            if (([string]$s.PaintKey) -ne $key -or -not $s.PaintPath) {
                $oldPath = $s.PaintPath
                if ($oldPath) { try { $oldPath.Dispose() } catch { } }
                $edge = [single](1.5 * $script:DpiScale)
                $half = [single](0.5 * $script:DpiScale)
                $x1 = [single]$s.Width - $edge; $y1 = [single]$s.Height - $edge
                $d = [single](31 * $script:DpiScale)
                $path = New-Object System.Drawing.Drawing2D.GraphicsPath
                $path.AddArc($half, $half, $d, $d, 180, 90)
                $path.AddArc($x1 - $d, $half, $d, $d, 270, 90)
                $path.AddArc($x1 - $d, $y1 - $d, $d, $d, 0, 90)
                $path.AddArc($half, $y1 - $d, $d, $d, 90, 90)
                $path.CloseFigure()
                $s.PaintPath = $path
                $s.PaintKey = $key
            }
            $g.DrawPath($script:PreviewPen, $s.PaintPath)
        }
        catch { }
    })
$wallInfo.Controls.Add($wallPreview)
try { $tip.SetToolTip($wallPreview, '单击查看原图') } catch { }

$lblWallTitle = New-Object System.Windows.Forms.Label
$lblWallTitle.Location = New-DpiPoint 24 332
$lblWallTitle.Size = New-DpiSize 404 30
$lblWallTitle.Font = Get-UIFont 12 ([System.Drawing.FontStyle]::Bold)
$lblWallTitle.ForeColor = $C_Text
$lblWallTitle.AutoEllipsis = $true
$lblWallTitle.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallTitle)

$lblWallMeta = New-Object System.Windows.Forms.Label
$lblWallMeta.Location = New-DpiPoint 24 364
$lblWallMeta.Size = New-DpiSize 404 22
$lblWallMeta.Font = Get-UIFont 9
$lblWallMeta.ForeColor = $C_SubText
$lblWallMeta.AutoEllipsis = $true
$lblWallMeta.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallMeta)

$lblWallSrc = New-Object System.Windows.Forms.Label
$lblWallSrc.Location = New-DpiPoint 24 386
$lblWallSrc.Size = New-DpiSize 404 20
$lblWallSrc.Font = Get-UIFont 8.5
$lblWallSrc.ForeColor = $C_Muted
$lblWallSrc.AutoEllipsis = $true
$lblWallSrc.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallSrc)

$lblWallHint = New-Object System.Windows.Forms.Label
$lblWallHint.Text = '单击左侧封面选套图 · ← → 切换单张 · 单击大图看原图'
$lblWallHint.Location = New-DpiPoint 24 408
$lblWallHint.Size = New-DpiSize 404 20
$lblWallHint.Font = Get-UIFont 8
$lblWallHint.ForeColor = $C_Muted
$lblWallHint.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.Add($lblWallHint)

$lblWallNow = New-Object System.Windows.Forms.Label
$lblWallNow.Text = ''
$lblWallNow.BackColor = $C_GreenSoft
$lblWallNow.ForeColor = $C_Green
$lblWallNow.Font = Get-UIFont 9.5 ([System.Drawing.FontStyle]::Bold)
$lblWallNow.TextAlign = 'MiddleCenter'
$lblWallNow.AutoEllipsis = $true
$lblWallNow.Visible = $false
$wallInfo.Controls.Add($lblWallNow)

$btnPrevImg = New-PillButton '◀ 上一张' 24 432 104 32 'soft'
$btnNextImg = New-PillButton '下一张 ▶' 324 432 104 32 'soft'
$lblImgIdx = New-Object System.Windows.Forms.Label
$lblImgIdx.Location = New-DpiPoint 128 432
$lblImgIdx.Size = New-DpiSize 196 32
$lblImgIdx.TextAlign = 'MiddleCenter'
$lblImgIdx.Font = Get-UIFont 9.5 ([System.Drawing.FontStyle]::Bold)
$lblImgIdx.ForeColor = $C_SubText
$lblImgIdx.BackColor = [System.Drawing.Color]::Transparent
$wallInfo.Controls.AddRange(@($btnPrevImg, $lblImgIdx, $btnNextImg))

$btnSetDesktop = New-PillButton '设为桌面壁纸' 24 14 196 40 'primary'
$btnSetLock = New-PillButton '设为锁屏壁纸' 232 14 196 40 'primary'
$btnSetBoth = New-PillButton '同时设为桌面 + 锁屏壁纸' 24 62 404 36 'soft'
$btnWallRandom = New-PillButton '随机一张设为桌面' 24 108 196 32 'ghost'
$btnOpenSetFolder = New-PillButton '打开所在文件夹' 232 108 196 32 'ghost'
$btnSetDesktop.Font = Get-UIFont 10.5 ([System.Drawing.FontStyle]::Bold)
$btnSetLock.Font = Get-UIFont 10.5 ([System.Drawing.FontStyle]::Bold)
$btnWallRandom.Font = Get-UIFont 9
$btnOpenSetFolder.Font = Get-UIFont 9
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
    if (-not (Test-Path -LiteralPath $destDir)) { throw ('找不到系统锁屏图片目录：' + $destDir) }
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
    # 只保留本次生成的 TxwLock_*（文件名自带毫秒时间戳）。不能按 LastWriteTime 排序：
    # Copy-Item 会保留源文件的修改时间，旧锁屏副本可能比新副本“更新”而被误删。
    Get-ChildItem -LiteralPath $destDir -Filter 'TxwLock_*' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -ine $dest } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    return $dest
}

function Get-DesktopWallpaperPath {
    try { return [string](Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallPaper -ErrorAction Stop).WallPaper } catch { return '' }
}
function Get-LockWallpaperPath {
    try { return [string](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP' -Name LockScreenImagePath -ErrorAction Stop).LockScreenImagePath } catch { return '' }
}

# 壁纸状态缓存：注册表只在启动/切换壁纸模式/窗口重新激活/设置壁纸后读取，窗口缩放与悬停不再反复查注册表
$script:CurDesktopPath = ''
$script:CurLockPath = ''
$script:LastBadgeKey = ''
function Refresh-WallState {
    $script:CurDesktopPath = [string](Get-DesktopWallpaperPath)
    $script:CurLockPath = [string](Get-LockWallpaperPath)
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
function Get-LockShortName {
    $lp = [string]$script:CurLockPath
    if ($lp -and ([System.IO.Path]::GetFileName($lp) -like 'TxwLock_*')) {
        if ($script:LastLockWall) { return (Get-ShortWallName ([string]$script:LastLockWall)) }
        # 没有状态记录时也不直接暴露 TxwLock_*.jpg 文件名，用生成时间戳显示为可读文字
        if ([System.IO.Path]::GetFileName($lp) -match '^TxwLock_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})') {
            return ('自定义锁屏图（' + $Matches[2] + '-' + $Matches[3] + ' ' + $Matches[4] + ':' + $Matches[5] + ' 设置）')
        }
        return '自定义锁屏图'
    }
    return (Get-ShortWallName $lp)
}

function Test-SamePath([string]$a, [string]$b) {
    if (-not $a -or -not $b) { return $false }
    try { return ([System.IO.Path]::GetFullPath($a) -ieq [System.IO.Path]::GetFullPath($b)) }
    catch { return ($a -ieq $b) }
}

function Save-LockWallState([string]$p) {
    $script:LastLockWall = $p
    try {
        $dir = Split-Path -Parent $script:WallStateFile
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $o = [ordered]@{ lock = $p; updated = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }
        [System.IO.File]::WriteAllText($script:WallStateFile, ($o | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { Write-AppLog 'WARN' ('保存壁纸状态失败：' + $script:WallStateFile + '：' + $_.Exception.Message) }
}

function Update-WallUsageBadges {
    $d = ([string]$script:CurDesktopPath) -replace '/', '\'
    $l = ([string]$script:LastLockWall) -replace '/', '\'
    $stateKey = $d + '|' + $l
    if ($script:LastBadgeKey -eq $stateKey) { return }
    $script:LastBadgeKey = $stateKey
    foreach ($c in $script:WallCards) {
        if (-not $c.UsageBadge) { continue }
        $pref = (((Join-Path $WallpaperLib $c.Dir) -replace '/', '\')).TrimEnd('\') + '\'
        $isD = ($d -and $d.StartsWith($pref, [System.StringComparison]::OrdinalIgnoreCase))
        $isL = ($l -and $l.StartsWith($pref, [System.StringComparison]::OrdinalIgnoreCase))
        $txt = ''; $w = Get-DpiPx 36
        if ($isD -and $isL) { $txt = '桌面+锁屏'; $w = Get-DpiPx 58 }
        elseif ($isD) { $txt = '桌面' }
        elseif ($isL) { $txt = '锁屏' }
        if ($txt) {
            if ($c.UsageBadge.Text -ne $txt) { $c.UsageBadge.Text = $txt }
            if ($c.UsageBadge.Width -ne $w) { $c.UsageBadge.Width = $w }
        }
        $vis = [bool]($isD -or $isL)
        if ($c.UsageBadge.Visible -ne $vis) {
            $c.UsageBadge.Visible = $vis
            if ($vis) { Set-RoundRegion $c.UsageBadge (Get-DpiPx 9) }
        }
    }
}

function Update-WallNowPill {
    if (-not $lblWallNow) { return }
    $t = ''
    if ($script:SelFullPath) {
        $isD = Test-SamePath ([string]$script:CurDesktopPath) $script:SelFullPath
        $isL = Test-SamePath ([string]$script:LastLockWall) $script:SelFullPath
        if ($isD -and $isL) { $t = '✓ 正在用作桌面 + 锁屏壁纸' }
        elseif ($isD) { $t = '✓ 正在用作桌面壁纸' }
        elseif ($isL) { $t = '✓ 正在用作锁屏壁纸' }
    }
    if ($t) { $lblWallNow.Text = $t }
    $lblWallNow.Visible = [bool]($t -and ($wallPanel.ClientSize.Height -ge (Get-DpiPx 600)))
}

function Update-WallStatus([string]$notice = '') {
    if ($script:Mode -ne 'wall') { return }
    $d = Get-ShortWallName ([string]$script:CurDesktopPath)
    $l = Get-LockShortName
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
    # 所有分类都保留完整操作（桌面 / 锁屏 / 同时设置），只按分类调整「随机」的默认目标
    if (-not $script:SelSet) { return }
    $cat = [string]$script:SelSet.Cat
    $btnSetDesktop.Visible = $true
    $btnSetDesktop.Text = '设为桌面壁纸'
    $btnSetLock.Visible = $true
    $btnSetLock.Text = '设为锁屏壁纸'
    $btnSetBoth.Visible = $true
    $btnWallRandom.Visible = $true
    if ($cat -eq 'P') { $btnWallRandom.Text = '随机一张设为锁屏' } else { $btnWallRandom.Text = '随机一张设为桌面' }
    $btnOpenSetFolder.Visible = $true
    $actH = Get-DpiPx 152
    try { if ($wallActions.Height -ne $actH) { $wallActions.Height = $actH } } catch { }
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
    # 预览图按当前预览框尺寸缩放解码并走 LRU 缓存；位图归缓存所有，这里只换引用不 Dispose
    $img = Get-PreviewBitmap $full ([int]$wallPreview.Width) ([int]$wallPreview.Height)
    if ($img) { $wallPreview.Image = $img }
    $single = ($files.Count -le 1)
    $btnPrevImg.Enabled = -not $single
    $btnNextImg.Enabled = -not $single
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
    $oldSid = [string]$script:SelSid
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
    # 只重绘「旧选中卡」和「新选中卡」，不再每次遍历 135 张卡片全量刷样式
    if ($oldSid -and $oldSid -ne $sid) {
        foreach ($c in $script:WallCards) {
            if ($c.Id -eq $oldSid) {
                Set-CardVisual $c.Panel 'normal'
                $c.TitleLabel.ForeColor = $C_Text
                break
            }
        }
    }
    foreach ($c in $script:WallCards) {
        if ($c.Id -eq $sid) {
            Set-CardVisual $c.Panel 'current'
            $c.TitleLabel.ForeColor = $C_AccentDark
            break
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
        Write-AppLog 'INFO' ('设置壁纸 [' + $kind + ']：' + $label)
        Refresh-WallState
        Update-WallStatus $msg
        try { Update-WallUsageBadges; Update-WallNowPill } catch { }
    }
    catch {
        Write-AppLog 'ERROR' ('设置壁纸失败 [' + $kind + ']：' + $script:SelFullPath + '：' + $_.Exception.Message)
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
    # 批量挂起布局：135 张卡片切换 Visible 只重排一次
    $wallGrid.SuspendLayout()
    try {
        foreach ($c in $script:WallCards) {
            $ok = $true
            if ($f -eq 'D' -or $f -eq 'P' -or $f -eq 'L') { if ([string]$c.Cat -ne $f) { $ok = $false } }
            elseif ($f -eq 'HD') { if ([string]$c.Cat -ne 'D' -and [string]$c.Cat -ne 'P') { $ok = $false } }
            if ($ok -and $q -ne '' -and -not $c.Hay.Contains($q)) { $ok = $false }
            if ($c.Panel.Visible -ne $ok) { $c.Panel.Visible = $ok }
            if ($ok) {
                $shown++; $shownImgs += $c.Files.Count
                if (-not $firstVis) { $firstVis = $c }
                if ($script:SelSid -and $c.Id -eq $script:SelSid) { $selVis = $true }
            }
        }
    }
    finally { $wallGrid.ResumeLayout($true) }
    if ($script:WallSets.Count -eq 0) {
        $lblCount.Text = '壁纸库未找到'
        foreach ($b in @($btnPrevImg, $btnNextImg, $btnSetDesktop, $btnSetLock, $btnSetBoth, $btnWallRandom, $btnOpenSetFolder)) {
            if ($b.Enabled) { $b.Enabled = $false }
        }
        if ($script:Mode -eq 'wall') { Show-EmptyState '未找到壁纸库' '请将壁纸库放到「图片\田曦薇壁纸库」，或用 -WallpaperDir 指定目录' }
    }
    else {
        $lblCount.Text = ('显示 ' + $shown + ' / ' + $script:WallSets.Count + ' 套 · ' + $shownImgs + ' 张')
        if ($shown -eq 0 -and $script:Mode -eq 'wall') { Show-EmptyState '没有找到匹配的壁纸' '换个关键词试试，或点搜索框右侧的 × 清空搜索' }
        elseif ($script:Mode -eq 'wall' -and $emptyPanel.Visible) { $emptyPanel.Visible = $false }
    }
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
    $cw = Get-DpiPx 132; $ch = Get-DpiPx 170
    $p = New-Object System.Windows.Forms.Panel
    $p.Size = New-Object System.Drawing.Size($cw, $ch)
    $p.Margin = New-DpiPadding 4 4 4 4
    $p.BackColor = $C_Surface
    $p.Cursor = [System.Windows.Forms.Cursors]::Hand
    $p.Tag = $m.Id
    Set-RoundRegion $p (Get-DpiPx 14)
    Add-CardBorder $p (Get-DpiPx 14)

    $pic = New-Object System.Windows.Forms.PictureBox
    $pic.Size = New-DpiSize 118 118
    $pic.Location = New-DpiPoint 7 7
    $pic.SizeMode = 'Zoom'
    $pic.BackColor = $C_ImageBg
    $pic.Cursor = [System.Windows.Forms.Cursors]::Hand
    $pic.Tag = $m.Id
    Set-RoundRegion $pic (Get-DpiPx 12)
    $thumb = Join-Path $WallpaperLib ('00_总览\thumbs\' + $m.Id + '.jpg')
    if (-not (Test-Path -LiteralPath $thumb)) { $thumb = Join-Path $WallpaperLib ('00_总览\covers\' + $m.Id + '.jpg') }
    $img = Load-Bitmap $thumb
    if ($img) { $pic.Image = $img }
    $p.Controls.Add($pic)

    $badge = New-Object System.Windows.Forms.Label
    $badge.Text = ($m.Count.ToString() + '张')
    $badge.Size = New-DpiSize 42 18
    $badge.Location = New-DpiPoint 70 6
    $badge.BackColor = $C_AccentSoft
    $badge.ForeColor = $C_AccentDark
    $badge.Font = Get-UIFont 7.5 ([System.Drawing.FontStyle]::Bold)
    $badge.TextAlign = 'MiddleCenter'
    $badge.Cursor = [System.Windows.Forms.Cursors]::Hand
    $badge.Tag = $m.Id
    Set-RoundRegion $badge (Get-DpiPx 9)
    $pic.Controls.Add($badge)

    $badgeUse = New-Object System.Windows.Forms.Label
    $badgeUse.Text = ''
    $badgeUse.Size = New-DpiSize 36 18
    $badgeUse.Location = New-DpiPoint 6 6
    $badgeUse.BackColor = $C_Green
    $badgeUse.ForeColor = [System.Drawing.Color]::White
    $badgeUse.Font = Get-UIFont 7.5 ([System.Drawing.FontStyle]::Bold)
    $badgeUse.TextAlign = 'MiddleCenter'
    $badgeUse.Visible = $false
    $badgeUse.Cursor = [System.Windows.Forms.Cursors]::Hand
    $badgeUse.Tag = $m.Id
    Set-RoundRegion $badgeUse (Get-DpiPx 9)
    $pic.Controls.Add($badgeUse)
    try { $tip.SetToolTip($pic, ('点击查看：' + (Get-WallShortTitle $m))) } catch { }

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = (Get-WallShortTitle $m)
    $lbl.Location = New-DpiPoint 8 128
    $lbl.Size = New-DpiSize 116 18
    $lbl.Font = Get-UIFont 8.5 ([System.Drawing.FontStyle]::Bold)
    $lbl.ForeColor = $C_Text
    $lbl.BackColor = [System.Drawing.Color]::Transparent
    $lbl.AutoEllipsis = $true
    $lbl.TextAlign = 'MiddleLeft'
    $lbl.Cursor = [System.Windows.Forms.Cursors]::Hand
    $lbl.Tag = $m.Id
    $p.Controls.Add($lbl)

    $sub = New-Object System.Windows.Forms.Label
    $sub.Text = $m.CatName
    $sub.Location = New-DpiPoint 8 147
    $sub.Size = New-DpiSize 116 16
    $sub.Font = Get-UIFont 7.5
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
        if ($pp -and $pp.Tag -ne $script:SelSid) {
            if (Get-PointerIn $pp) { return }
            Set-CardVisual $pp 'normal'
        }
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
    $shortT = [string](Get-WallShortTitle $m)
    $hayW = ($m.Id + ' ' + $m.Title + ' ' + $shortT + ' ' + $m.CatName + ' ' + $m.Origin).ToLower()
    return [pscustomobject]@{ Id = $m.Id; Cat = $m.Cat; CatName = $m.CatName; Title = $m.Title; ShortTitle = $shortT; Origin = $m.Origin; Dir = $m.Dir; Files = $m.Files; Panel = $p; TitleLabel = $lbl; UsageBadge = $badgeUse; Hay = $hayW }
}

# 壁纸卡片按需构建：只有真正进入「壁纸」模式时才创建 135 张卡片并解码缩略图
# [int]$chunk = 0：一次性建完（切到壁纸模式时用）；$chunk > 0：只建 $chunk 张，返回是否已全部完成（供空闲预热用）
function Initialize-WallCards([int]$chunk = 0) {
    if ($script:WallBuilt) { return $true }
    if (-not $script:WallBuildStarted) {
        $script:WallBuildStarted = $true
        $script:WallBuildIndex = 0
        $wallCatCounts = @{}
        foreach ($s in $script:WallSets) {
            $k = [string]$s.Cat
            if (-not $wallCatCounts.ContainsKey($k)) { $wallCatCounts[$k] = 0 }
            $wallCatCounts[$k]++
        }
        $nD = 0; if ($wallCatCounts.ContainsKey('D')) { $nD = $wallCatCounts['D'] }
        $nP = 0; if ($wallCatCounts.ContainsKey('P')) { $nP = $wallCatCounts['P'] }
        $nL = 0; if ($wallCatCounts.ContainsKey('L')) { $nL = $wallCatCounts['L'] }
        Add-WallTab 'ALL' ('全部 ' + ($nD + $nP + $nL))
        Add-WallTab 'D' ('横屏电脑 ' + $nD)
        Add-WallTab 'P' ('竖屏手机 ' + $nP)
        Add-WallTab 'HD' ('全部高清 ' + ($nD + $nP))
        Add-WallTab 'L' ('旧版精选 ' + $nL)
        Update-TabStyles $script:WallTabButtons $script:WallFilter
        $wallGrid.SuspendLayout()
    }
    $total = $script:WallSets.Count
    $i = [int]$script:WallBuildIndex
    $end = $total
    if ($chunk -gt 0 -and ($i + $chunk) -lt $total) { $end = $i + $chunk }
    try {
        while ($i -lt $end) {
            $card = New-WallCard $script:WallSets[$i]
            $script:WallCards.Add($card) | Out-Null
            $i++
        }
    }
    catch {
        # 出错时安全收尾，下一次调用可从断点重试
        $script:WallBuildIndex = $i
        throw
    }
    $script:WallBuildIndex = $i
    if ($i -ge $total) {
        $wallGrid.ResumeLayout($true)
        $script:LastBadgeKey = ''
        $script:WallBuilt = $true
        return $true
    }
    return $false
}

# 图标模式空闲时把壁纸卡片分片预热（每 100ms 建 8 张，约 1.7s 完成），这样首次点「壁纸」不再一次性卡顿
$script:WallWarmTimer = New-Object System.Windows.Forms.Timer
$script:WallWarmTimer.Interval = 100
$script:WallWarmTimer.Add_Tick({
        try {
            if ($script:Mode -eq 'wall' -or $script:WallBuilt) { $script:WallWarmTimer.Stop(); return }
            $done = Initialize-WallCards 8
            if ($done) { $script:WallWarmTimer.Stop() }
        }
        catch {
            $script:WallWarmTimer.Stop()
            Write-AppLog 'WARN' ('壁纸卡片空闲预热中断：' + $_.Exception.Message)
        }
    })

function Set-WallLayout {
    $w = $wallPanel.ClientSize.Width
    $h = $wallPanel.ClientSize.Height
    if ($w -lt (Get-DpiPx 200) -or $h -lt (Get-DpiPx 200)) { return }
    $lw = [int]($w * 0.60)
    $lwMax = Get-DpiPx 758
    $lwMin = Get-DpiPx 650
    $rightMin = Get-DpiPx 390
    if ($lw -gt $lwMax) { $lw = $lwMax }
    if ($lw -lt $lwMin) { $lw = $lwMin }
    if (($w - $lw) -lt $rightMin) { $lw = $w - $rightMin }
    if ($lw -lt (Get-DpiPx 60)) { return }
    # 尺寸与按钮可见状态都没变时跳过重复 SetBounds（避免每次选图/重绘触发无谓的布局与重绘）
    $layKey = "$w|$h|$($btnSetBoth.Visible)|$($btnSetDesktop.Visible)|$($btnSetLock.Visible)|$($btnWallRandom.Visible)|$($btnOpenSetFolder.Visible)|$($wallActions.Height)"
    if ($script:LastLayoutKey -eq $layKey) { return }
    $script:LastLayoutKey = $layKey
    $wallLeft.SetBounds(0, 0, $lw, $h)
    $rw = $w - $lw
    $wallRight.SetBounds($lw, 0, $rw, $h)

    $pad = Get-DpiPx 24
    $top = Get-DpiPx 18
    $iw = $rw - (Get-DpiPx 48)
    $iwMin = Get-DpiPx 240
    if ($iw -lt $iwMin) { $iw = $iwMin }
    $ph = [int]($iw * 0.74)
    $phMax = Get-DpiPx 332
    $phMin = Get-DpiPx 200
    if ($ph -gt $phMax) { $ph = $phMax }
    if ($ph -lt $phMin) { $ph = $phMin }
    $wallPreview.SetBounds($pad, $top, $iw, $ph)
    Set-RoundRegion $wallPreview (Get-DpiPx 16)

    $ty = $top + $ph + (Get-DpiPx 12)
    $lblWallTitle.SetBounds($pad, $ty, $iw, (Get-DpiPx 30))
    $lblWallMeta.SetBounds($pad, $ty + (Get-DpiPx 32), $iw, (Get-DpiPx 22))
    $lblWallSrc.SetBounds($pad, $ty + (Get-DpiPx 54), $iw, (Get-DpiPx 20))
    $lblWallHint.SetBounds($pad, $ty + (Get-DpiPx 76), $iw, (Get-DpiPx 20))
    $navY = $ty + (Get-DpiPx 102)
    $navW = Get-DpiPx 104
    $roW = Get-DpiPx 208
    $btnPrevImg.SetBounds($pad, $navY, $navW, (Get-DpiPx 32))
    $btnNextImg.SetBounds($pad + $iw - $navW, $navY, $navW, (Get-DpiPx 32))
    $lblImgIdx.SetBounds($pad + $navW, $navY, $iw - $roW, (Get-DpiPx 32))

    $gap10 = Get-DpiPx 10
    $bw = [int](($iw - $gap10) / 2)
    if ($btnSetBoth.Visible) {
        $btnSetDesktop.SetBounds($pad, (Get-DpiPx 14), $bw, (Get-DpiPx 40))
        $btnSetLock.SetBounds($pad + $bw + $gap10, (Get-DpiPx 14), $bw, (Get-DpiPx 40))
        $btnSetBoth.SetBounds($pad, (Get-DpiPx 62), $iw, (Get-DpiPx 36))
        $btnWallRandom.SetBounds($pad, (Get-DpiPx 108), $bw, (Get-DpiPx 32))
        $btnOpenSetFolder.SetBounds($pad + $bw + $gap10, (Get-DpiPx 108), $bw, (Get-DpiPx 32))
    }
    elseif ($btnSetDesktop.Visible -or $btnSetLock.Visible) {
        if ($btnSetDesktop.Visible) { $btnSetDesktop.SetBounds($pad, (Get-DpiPx 14), $iw, (Get-DpiPx 40)) }
        else { $btnSetLock.SetBounds($pad, (Get-DpiPx 14), $iw, (Get-DpiPx 40)) }
        $btnWallRandom.SetBounds($pad, (Get-DpiPx 64), $bw, (Get-DpiPx 34))
        $btnOpenSetFolder.SetBounds($pad + $bw + $gap10, (Get-DpiPx 64), $bw, (Get-DpiPx 34))
    }
    foreach ($rb in @($btnPrevImg, $btnNextImg, $btnSetDesktop, $btnSetLock, $btnSetBoth, $btnWallRandom, $btnOpenSetFolder)) {
        if ($rb.Visible) { Set-RoundRegion $rb ([int]($rb.Height / 2)) }
    }
    $lblWallNow.SetBounds($pad, $navY + (Get-DpiPx 46), $iw, (Get-DpiPx 30))
    Set-RoundRegion $lblWallNow (Get-DpiPx 15)
    $lblWallHint.Visible = ($h -ge (Get-DpiPx 560))
    try { Update-WallNowPill } catch { }
}
# 拖拽缩放窗口时用 30ms 定时器合并重排（节流），松手后只做一次完整布局
$script:LayoutTimer = New-Object System.Windows.Forms.Timer
$script:LayoutTimer.Interval = 30
$script:LayoutTimer.Add_Tick({
        $script:LayoutTimer.Stop()
        try { if ($script:Mode -eq 'wall') { Set-WallLayout } } catch { }
    })
$wallPanel.Add_Resize({
        try {
            $script:LayoutTimer.Stop()
            $script:LayoutTimer.Start()
        }
        catch { }
    })

function Reset-SearchBox {
    if ($txtSearch.Focused) {
        # 聚焦中：保持真实输入态（无占位文字、玫瑰色聚焦环），避免把占位文字当成搜索词
        $script:PhActive = $false
        $txtSearch.ForeColor = $C_Text
        $txtSearch.Text = ''
        $btnClearSearch.Visible = $false
        $searchBox.BackColor = $C_AccentBorder
        return
    }
    $searchBox.BackColor = $C_SearchBorder
    $script:PhActive = $true
    $txtSearch.ForeColor = $C_Muted
    $txtSearch.Text = $script:PhText
    $btnClearSearch.Visible = $false
}
function Set-Mode([string]$m) {
    $script:Mode = $m
    $isWall = ($m -eq 'wall')
    if ($isWall) { Initialize-WallCards } else { Initialize-ThemeCards }
    $content.Visible = -not $isWall
    $wallPanel.Visible = $isWall
    if ($isWall) { $wallPanel.BringToFront(); Set-WallLayout } else { $content.BringToFront() }
    $tabs.Visible = -not $isWall
    $wallTabs.Visible = $isWall
    if ($isWall) {
        Set-ButtonStyle $btnModeIcons 'tab'
        Set-ButtonStyle $btnModeWall 'primary'
        Refresh-WallState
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
# 窗口重新激活时刷新一次壁纸状态（用户在系统里换了壁纸也能及时反映到角标/胶囊/状态栏）
$form.Add_Activated({
        try {
            if ($script:Mode -eq 'wall' -and -not $script:Applying) {
                Refresh-WallState
                Update-WallUsageBadges
                Update-WallNowPill
                Update-WallStatus
            }
        }
        catch { }
    })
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
$btnWallDir.Add_Click({
        if (-not (Open-InExplorer $WallpaperLib)) {
            $status.ForeColor = $C_Amber
            $status.Text = '未找到壁纸库：请将壁纸库放到「图片\田曦薇壁纸库」，或用 -WallpaperDir 指定目录'
        }
    })
$btnPacks.Add_Click({ [void](Open-InExplorer $Root) })
$lblNotice.Add_Click({
        $doc = Join-Path $Root '壁纸库版权声明.md'
        if (-not (Test-Path -LiteralPath $doc)) {
            $status.ForeColor = $C_Amber
            $status.Text = '未找到版权声明文档：请确认「壁纸库版权声明.md」与主脚本位于同一目录'
            return
        }
        try {
            Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + $doc + '"')
        }
        catch {
            Write-AppLog 'WARN' ('打开版权声明失败：' + $doc + '：' + $_.Exception.Message)
            $status.ForeColor = $C_Amber
            $status.Text = '无法打开版权声明，请手动查看：' + $doc
        }
    })
$btnModeIcons.Add_Click({ Set-Mode 'icons' })
$btnModeWall.Add_Click({ Set-Mode 'wall' })
$btnSetDesktop.Add_Click({ Invoke-WallAction 'desktop' })
$btnSetLock.Add_Click({ Invoke-WallAction 'lock' })
$btnSetBoth.Add_Click({ Invoke-WallAction 'both' })
$btnWallRandom.Add_Click({ Invoke-WallRandom })
$btnOpenSetFolder.Add_Click({
        $d = ''
        if ($script:SelSet) { $d = Join-Path $WallpaperLib $script:SelSet.Dir }
        if (-not (Open-InExplorer $d)) { [void](Open-InExplorer $WallpaperLib) }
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
        if ($e.Control -and ($e.KeyCode -eq [System.Windows.Forms.Keys]::F -or $e.KeyCode -eq [System.Windows.Forms.Keys]::E)) {
            $txtSearch.Focus(); $txtSearch.SelectAll(); $e.SuppressKeyPress = $true
        }
        elseif ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) {
            # 对齐 Windows 搜索框习惯：搜索框有内容时 Esc 先清空搜索，再按一次才关闭窗口
            if ($txtSearch.Focused -and -not $script:PhActive -and $txtSearch.Text.Length -gt 0) {
                $txtSearch.Text = ''
                if ($script:Mode -eq 'wall') { Update-WallFilter } else { Update-Filter }
                $e.SuppressKeyPress = $true
            }
            else { $form.Close() }
        }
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
            if ($emptyPanel.Visible) { Set-EmptyStatePos }
            $script:LayoutTimer.Stop()
            $script:LayoutTimer.Start()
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
            # 启动时不抢占搜索框焦点，先完整展示占位提示；点击或 Ctrl+F 再进入聚焦态
            try { $form.ActiveControl = $null } catch { }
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
            # 图标模式下空闲预热壁纸卡片（分片，不阻塞操作）；快照模式无需预热
            if ($script:Mode -eq 'icons' -and -not $script:SnapshotPath) { try { $script:WallWarmTimer.Start() } catch { } }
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
                    Write-AppLog 'ERROR' ('保存快照失败：' + $_.Exception.Message)
                    [System.IO.File]::WriteAllText(($script:SnapshotPath + '.err.txt'), $_.Exception.ToString(), [System.Text.Encoding]::UTF8)
                }
                $form.Close()
            }
        }
        catch {
            Write-AppLog 'ERROR' ('界面启动失败：' + $_.Exception.Message)
            if ($script:SnapshotPath) { [System.IO.File]::WriteAllText(($script:SnapshotPath + '.err.txt'), $_.Exception.ToString(), [System.Text.Encoding]::UTF8) }
        }
    })
[void]$form.ShowDialog()