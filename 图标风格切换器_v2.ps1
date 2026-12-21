param(
    [string]$Apply = '',
    [switch]$List,
    [string]$Snapshot = '',
    [string]$SnapMode = 'icons',
    [string]$SnapSet = '',
    [string]$SnapFilter = '',
    [string]$WallpaperDir = '',
    [string]$SetLock = '',
    [switch]$RegistryOnly,
    [string]$ImportWallpaper = '',
    [switch]$Doctor,
    [switch]$RepairTheme
)

$ErrorActionPreference = 'Stop'
$script:AppVersion = '3.3.2'

# v3.3.2：隔离 C# 编译环境。全局 LIB/INCLUDE 若残留已卸载 SDK 路径（如 10.0.19041.0），
# Add-Type 内部 csc 会把"搜索路径无效"作为警告抛出；在 $ErrorActionPreference='Stop' 下
# 该警告升级为致命错误，导致启动即静默崩溃。仅清空当前进程，不改系统配置。
$env:LIB = ''
$env:INCLUDE = ''

$Root = $PSScriptRoot
$PacksRoot = Join-Path $Root 'packs'
$ThemesFile = Join-Path $Root 'themes_v2.json'
$script:DriveLetters = @('C', 'D', 'E')
$script:ExplicitWallpaperDir = $WallpaperDir

# 用户状态与日志放 LocalAppData（不污染程序目录）；壁纸库优先识别完整发行包内置的「程序目录\田曦薇壁纸库」，其次取「图片\田曦薇壁纸库」已知文件夹，可用环境变量、-WallpaperDir 或应用内保存的路径覆盖
if ($env:LOCALAPPDATA) { $AppDataDir = Join-Path $env:LOCALAPPDATA 'TianXiweiStyleGallery' }
elseif ($env:APPDATA) { $AppDataDir = Join-Path $env:APPDATA 'TianXiweiStyleGallery' }
else { $AppDataDir = Join-Path $Root 'data' }
$LogFile = Join-Path $AppDataDir 'app.log'
$WallStateFile = Join-Path $AppDataDir 'wall_state.json'
$LegacyWallStateFile = Join-Path $Root 'wall_state.json'
$SettingsFile = Join-Path $AppDataDir 'settings.json'
$HelperResultFile = Join-Path $AppDataDir 'helper_result.json'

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

# ---------- 用户设置（模式 / 筛选 / 自定义壁纸库 / 窗口位置） ----------
function New-DefaultSettings {
    return [ordered]@{
        version      = 1
        mode         = 'icons'
        iconFilter   = 'all'
        wallFilter   = 'ALL'
        wallpaperLib = ''
        lastWallSet  = ''
        window       = $null
        dpiRestartAt = ''
    }
}
function Read-SettingsFile([string]$path) {
    $cfg = New-DefaultSettings
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $cfg }
    try {
        $j = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($j.mode -in @('icons', 'wall')) { $cfg.mode = [string]$j.mode }
        if ([string]$j.iconFilter -match '^(all|default|0[1-9]|10)$') { $cfg.iconFilter = [string]$j.iconFilter }
        if ([string]$j.wallFilter -in @('ALL', 'D', 'P', 'HD', 'L')) { $cfg.wallFilter = [string]$j.wallFilter }
        if ($j.wallpaperLib) { $cfg.wallpaperLib = [string]$j.wallpaperLib }
        if ([string]$j.lastWallSet -match '^[A-Za-z0-9_-]+$') { $cfg.lastWallSet = [string]$j.lastWallSet }
        if ($j.window) {
            $wx = [int]$j.window.x; $wy = [int]$j.window.y; $ww = [int]$j.window.w; $wh = [int]$j.window.h
            if ($ww -ge 500 -and $wh -ge 360 -and $ww -le 12000 -and $wh -le 12000) {
                $cfg.window = [pscustomobject]@{ x = $wx; y = $wy; w = $ww; h = $wh; maximized = [bool]$j.window.maximized }
            }
        }
        if ($j.dpiRestartAt) { $cfg.dpiRestartAt = [string]$j.dpiRestartAt }
    }
    catch { Write-AppLog 'WARN' ('读取设置失败：' + $path + '：' + $_.Exception.Message) }
    return $cfg
}
function Write-SettingsFile([string]$path, $cfg) {
    try {
        $dir = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $tmp = $path + '.tmp'
        [System.IO.File]::WriteAllText($tmp, ($cfg | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
        if (Test-Path -LiteralPath $path) {
            try { [System.IO.File]::Replace($tmp, $path, $null) }  # 原子覆盖旧配置，避免杀软/占用时 Move-Item -Force 失败
            catch { [System.IO.File]::Copy($tmp, $path, $true); Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        }
        else { Move-Item -LiteralPath $tmp -Destination $path -Force }
    }
    catch { Write-AppLog 'WARN' ('写入设置失败：' + $path + '：' + $_.Exception.Message) }
}

# 测试钩子模式 / 快照 / CLI 动作不读写真实用户设置，保证回归测试不受本机历史配置影响
$script:SettingsAllowed = ($Snapshot -eq '' -and -not $List -and -not $Apply -and -not $SetLock -and -not $Doctor -and -not $RepairTheme -and -not $env:TXW_TEST_OUT)
if ($script:SettingsAllowed) { $script:Config = Read-SettingsFile $SettingsFile }
elseif (($Doctor -or $ImportWallpaper) -and -not $env:TXW_TEST_OUT) { $script:Config = Read-SettingsFile $SettingsFile }  # 只读加载：Doctor 报告真实壁纸库、CLI 导入保留其他设置
else { $script:Config = New-DefaultSettings }

function Save-AppSettings([switch]$WithWindow) {
    if (-not $script:SettingsAllowed) { return }
    try {
        if ($script:Mode) { $script:Config.mode = [string]$script:Mode }
        if ($script:Filter) { $script:Config.iconFilter = [string]$script:Filter }
        if ($script:WallFilter) { $script:Config.wallFilter = [string]$script:WallFilter }
        if ($script:SelSid) { $script:Config.lastWallSet = [string]$script:SelSid }
        if ($WithWindow -and $script:FormRef -and -not $script:FormRef.IsDisposed) {
            $ws0 = $script:FormRef.WindowState
            $b = $script:FormRef.Bounds
            if ($ws0 -ne [System.Windows.Forms.FormWindowState]::Normal) { $b = $script:FormRef.RestoreBounds }
            if ($b.Width -gt 0 -and $b.Height -gt 0) {
                $script:Config.window = [pscustomobject]@{ x = [int]$b.X; y = [int]$b.Y; w = [int]$b.Width; h = [int]$b.Height; maximized = ($ws0 -eq [System.Windows.Forms.FormWindowState]::Maximized) }
            }
        }
        Write-SettingsFile $SettingsFile $script:Config
    }
    catch { Write-AppLog 'WARN' ('保存设置失败：' + $_.Exception.Message) }
}

function Test-WallpaperLibRoot([string]$dir) {
    if (-not $dir) { return $false }
    try { return (Test-Path -LiteralPath (Join-Path $dir '00_总览\壁纸库清单.json')) } catch { return $false }
}

function Get-BundledWallpaperLibDir {
    return [System.IO.Path]::GetFullPath((Join-Path $Root '田曦薇壁纸库'))
}

function Test-WallpaperLibIsBundled([string]$dir) {
    if (-not $dir) { return $false }
    try { return ([System.IO.Path]::GetFullPath($dir) -ieq (Get-BundledWallpaperLibDir)) } catch { return $false }
}

function Get-WallpaperManifestRoot([string]$path) {
    if (-not $path) { return '' }
    try {
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            if ((Split-Path $path -Leaf) -ieq '壁纸库清单.json') {
                $par = Split-Path $path -Parent
                if ((Split-Path $par -Leaf) -ieq '00_总览') { return [System.IO.Path]::GetFullPath((Split-Path $par -Parent)) }
            }
            return ''
        }
    }
    catch { return '' }
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { return '' }
    foreach ($cand in @($path, (Join-Path $path '田曦薇壁纸库'))) {
        if (Test-WallpaperLibRoot $cand) { return [System.IO.Path]::GetFullPath($cand) }
    }
    try {
        $hits = @(Get-ChildItem -LiteralPath $path -Directory -ErrorAction SilentlyContinue | Where-Object { Test-WallpaperLibRoot $_.FullName })
        if ($hits.Count -eq 1) { return [System.IO.Path]::GetFullPath($hits[0].FullName) }
    }
    catch { }
    return ''
}

function Resolve-WallpaperLib([string]$explicit) {
    if ($explicit) { return [System.IO.Path]::GetFullPath($explicit) }
    if ($env:TXW_WALLPAPER_LIB) { return [System.IO.Path]::GetFullPath($env:TXW_WALLPAPER_LIB) }
    if ($script:Config -and $script:Config.wallpaperLib) {
        try {
            $saved = [System.IO.Path]::GetFullPath([string]$script:Config.wallpaperLib)
            if (Test-WallpaperLibRoot $saved) { return $saved }
        }
        catch { }
    }
    $bundled = Get-BundledWallpaperLibDir
    if (Test-WallpaperLibRoot $bundled) { return $bundled }
    $pics = ''
    try { $pics = [Environment]::GetFolderPath('MyPictures') } catch { }
    if ($pics) {
        $cand = Join-Path $pics '田曦薇壁纸库'
        if (Test-WallpaperLibRoot $cand) { return $cand }
    }
    if ($env:USERPROFILE) {
        $cand2 = Join-Path $env:USERPROFILE 'Pictures\田曦薇壁纸库'
        if (Test-WallpaperLibRoot $cand2) { return $cand2 }
    }
    if ($pics) { return (Join-Path $pics '田曦薇壁纸库') }
    return $bundled
}
$WallpaperLib = Resolve-WallpaperLib $WallpaperDir

function Expand-WallpaperArchive([string]$zipPath, [string]$targetDir, [scriptblock]$onProgress = $null) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) { throw ('找不到压缩包：' + $zipPath) }
    $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ('txw_import_' + [Guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $tmpDir -Force)
    $zip = $null
    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
        $entries = @($zip.Entries)
        $total = $entries.Count
        $done = 0
        $sep = [System.IO.Path]::DirectorySeparatorChar
        $sepS = [string]$sep
        $tmpFull = [System.IO.Path]::GetFullPath($tmpDir)
        if (-not $tmpFull.EndsWith($sepS)) { $tmpFull += $sepS }
        foreach ($en in $entries) {
            $rel = ([string]$en.FullName).Replace('/', $sepS).Replace('\', $sepS)
            if (-not $rel -or $rel.EndsWith($sepS) -or -not $en.Name) { $done++; continue }
            if ([System.IO.Path]::IsPathRooted($rel) -or $rel -match '^[A-Za-z]:') { throw '压缩包包含非法路径，已中止导入' }
            $dest = [System.IO.Path]::GetFullPath((Join-Path $tmpDir $rel))
            if (-not $dest.StartsWith($tmpFull, [System.StringComparison]::OrdinalIgnoreCase)) { throw '压缩包包含非法路径，已中止导入' }
            $par = Split-Path $dest -Parent
            if (-not (Test-Path -LiteralPath $par)) { [void](New-Item -ItemType Directory -Path $par -Force) }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($en, $dest, $true)
            $done++
            if ($onProgress -and ($done % 25 -eq 0 -or $done -eq $total)) { & $onProgress $done $total }
        }
        $manifest = Get-ChildItem -LiteralPath $tmpDir -Recurse -Filter '壁纸库清单.json' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Directory.Name -eq '00_总览' } | Select-Object -First 1
        if (-not $manifest) { throw '压缩包内未找到 00_总览\壁纸库清单.json，不是有效的壁纸库分享包' }
        $rootSrc = Split-Path $manifest.Directory.FullName -Parent
        $targetFull = [System.IO.Path]::GetFullPath($targetDir)
        if ($targetFull.Length -lt 4) { throw '目标目录不合法' }
        $parentT = Split-Path $targetFull -Parent
        if (-not (Test-Path -LiteralPath $parentT)) { [void](New-Item -ItemType Directory -Path $parentT -Force) }
        # 事务式替换：先把旧库改名备份，新库就位后再清理备份；任何一步失败都尽量回滚，避免旧壁纸丢失
        $hadTarget = Test-Path -LiteralPath $targetFull
        $backup = $targetFull + '.bak_' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
        if ($hadTarget) { Move-Item -LiteralPath $targetFull -Destination $backup -Force }
        try {
            try { Move-Item -LiteralPath $rootSrc -Destination $targetFull -Force }
            catch { Copy-Item -LiteralPath $rootSrc -Destination $targetFull -Recurse -Force }
        }
        catch {
            $origErr = $_
            if ($hadTarget -and (Test-Path -LiteralPath $backup)) {
                try {
                    if (Test-Path -LiteralPath $targetFull) { Remove-Item -LiteralPath $targetFull -Recurse -Force -ErrorAction SilentlyContinue }
                    if (-not (Test-Path -LiteralPath $targetFull)) { Move-Item -LiteralPath $backup -Destination $targetFull -Force -ErrorAction Stop }
                }
                catch { Write-AppLog 'ERROR' ('导入回滚失败，旧壁纸库备份保留在：' + $backup) }
            }
            throw $origErr
        }
        if ($hadTarget) {
            try { Remove-Item -LiteralPath $backup -Recurse -Force -ErrorAction Stop }
            catch { Write-AppLog 'WARN' ('旧壁纸库备份清理失败，可手动删除：' + $backup) }
        }
        return $targetFull
    }
    finally {
        if ($zip) { try { $zip.Dispose() } catch { } }
        try { if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue } } catch { }
    }
}

function Import-WallpaperInput([string]$inputPath, [scriptblock]$onProgress = $null) {
    if (-not $inputPath) { throw '未选择壁纸库文件或文件夹' }
    if ([System.IO.Path]::GetExtension($inputPath) -ieq '.zip') {
        $pics = ''
        try { $pics = [Environment]::GetFolderPath('MyPictures') } catch { }
        if (-not $pics) { $pics = Join-Path $env:USERPROFILE 'Pictures' }
        $target = Join-Path $pics '田曦薇壁纸库'
        return (Expand-WallpaperArchive $inputPath $target $onProgress)
    }
    $root = Get-WallpaperManifestRoot $inputPath
    if (-not $root) { throw '所选位置未找到壁纸库清单（00_总览\壁纸库清单.json）' }
    return $root
}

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

# ---------- 主题文件体检与修复（Custom.theme 非标准 .A/.W 段） ----------
# 部分桌面美化工具会把 %LOCALAPPDATA%\Microsoft\Windows\Themes\Custom.theme 重写成带
# [Section.A] / [Section.W] 重复段的非标准格式（.W 值为类 UTF-7 乱码路径）。explorer 加载
# DirectUI/图标时可能因此崩溃（DUI70 访问违例），这里负责检测、备份并修复。
$script:ThemeFileOverride = [string]$env:TXW_THEME_FILE
function Get-CustomThemePath {
    if ($script:ThemeFileOverride) { return $script:ThemeFileOverride }
    if ($env:LOCALAPPDATA) { return (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Themes\Custom.theme') }
    return ''
}

function Get-ThemeTextCodec([byte[]]$Bytes) {
    # 按 BOM 识别编码；无 BOM 时用 Latin-1 无损往返，保留 ANSI/GBK 原始字节，仅处理 ASCII 节头与键名
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) {
        return @{ Kind = 'utf16'; Text = [System.Text.Encoding]::Unicode.GetString($Bytes, 2, $Bytes.Length - 2) }
    }
    if ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) {
        return @{ Kind = 'utf8'; Text = [System.Text.Encoding]::UTF8.GetString($Bytes, 3, $Bytes.Length - 3) }
    }
    return @{ Kind = 'ansi'; Text = [System.Text.Encoding]::GetEncoding(28591).GetString($Bytes) }
}

function Convert-ThemeTextToBytes([string]$Text, [string]$Kind) {
    if ($Kind -eq 'utf16') {
        $body = [System.Text.Encoding]::Unicode.GetBytes($Text)
        $out = New-Object byte[] ($body.Length + 2)
        $out[0] = 0xFF; $out[1] = 0xFE
        [Array]::Copy($body, 0, $out, 2, $body.Length)
        return $out
    }
    if ($Kind -eq 'utf8') {
        $body = [System.Text.Encoding]::UTF8.GetBytes($Text)
        $out = New-Object byte[] ($body.Length + 3)
        $out[0] = 0xEF; $out[1] = 0xBB; $out[2] = 0xBF
        [Array]::Copy($body, 0, $out, 3, $body.Length)
        return $out
    }
    return [System.Text.Encoding]::GetEncoding(28591).GetBytes($Text)
}

function Get-SanitizedThemeText([string]$Text) {
    $lines = @($Text -split "`r?`n")
    $keep = New-Object System.Collections.ArrayList
    $skip = $false
    $removedSections = 0
    $removedKeys = 0
    foreach ($line in $lines) {
        $t = ([string]$line).Trim()
        if ($t -match '^\[(.+)\]$') {
            $sec = [string]$Matches[1]
            if ($sec -match '\.(?:A|W)$') { $skip = $true; $removedSections++; continue }
            $skip = $false
            [void]$keep.Add($line)
            continue
        }
        if ($skip) { continue }
        if ($t -match '^[^;#\[]+=(.*)$') {
            $v = ([string]$Matches[1]).Trim()
            # 类 UTF-7 乱码值（如 +ACU-USERPROFILE+ACUAXA-... / +ntiLpA-）：正常路径/文本不会以 +xxx- 开头且不含分隔符
            if ($v -match '^\+[A-Za-z0-9+/]{2,}-' -and $v -notmatch '[\\/:]') { $removedKeys++; continue }
        }
        [void]$keep.Add($line)
    }
    while ($keep.Count -gt 0 -and (([string]$keep[$keep.Count - 1]).Trim() -eq '')) { $keep.RemoveAt($keep.Count - 1) }
    $out = ($keep.ToArray() -join "`r`n") + "`r`n"
    return @{ Text = $out; RemovedSections = $removedSections; RemovedKeys = $removedKeys }
}

function Get-ThemeMissingPaths([string]$Text, [string]$Kind = 'ansi') {
    $miss = New-Object System.Collections.ArrayList
    $latin1 = [System.Text.Encoding]::GetEncoding(28591)
    foreach ($line in @($Text -split "`r?`n")) {
        if (([string]$line) -notmatch '^\s*[^;#\[]+=(.*)$') { continue }
        $v = ([string]$Matches[1]).Trim()
        if ($v -notmatch '\.(?:ico|cur|ani|jpg|jpeg|png|bmp|msstyles|dll)(?:,-?\d+)?(?:,\d+)?$') { continue }
        if ($Kind -eq 'ansi') { try { $v = [System.Text.Encoding]::Default.GetString($latin1.GetBytes($v)) } catch { } }  # Latin-1 无损文本还原为系统 ANSI 文本
        $raw = (($v -replace ',\s*-?\d+\s*$', '')).Trim('"')
        if ($raw.StartsWith('@')) { continue }  # @mmres.dll,-800 等资源引用不按路径校验
        $exp = ''
        try { $exp = [Environment]::ExpandEnvironmentVariables($raw) } catch { $exp = $raw }
        if ($exp -and -not (Test-Path -LiteralPath $exp)) { [void]$miss.Add($exp) }
    }
    return @($miss)
}

function Test-CustomThemeHealth {
    $p = Get-CustomThemePath
    $o = [ordered]@{ Path = $p; Exists = $false; Healthy = $true; NonStandardSections = 0; Message = '' }
    if (-not $p -or -not (Test-Path -LiteralPath $p -PathType Leaf)) {
        $o.Message = '未找到主题文件'
        return [pscustomobject]$o
    }
    $o.Exists = $true
    try {
        $bytes = [System.IO.File]::ReadAllBytes($p)
        $codec = Get-ThemeTextCodec $bytes
        $n = 0
        foreach ($line in @(([string]$codec.Text) -split "`r?`n")) {
            if ($line -match '^\s*\[.+\.(?:A|W)\]\s*$') { $n++ }
        }
        $o.NonStandardSections = $n
        $o.Healthy = ($n -eq 0)
        if ($n -gt 0) { $o.Message = ('发现 ' + $n + ' 个非标准 .A/.W 段（美化软件重写痕迹），建议修复') }
        else { $o.Message = '格式正常' }
    }
    catch { $o.Healthy = $false; $o.Message = '读取失败：' + $_.Exception.Message }
    return [pscustomobject]$o
}

function Repair-CustomThemeFile {
    param([string]$Path = '', [switch]$Quiet)
    if (-not $Path) { $Path = Get-CustomThemePath }
    $res = [ordered]@{ Path = $Path; Exists = $false; Ok = $true; Repaired = $false; Backup = ''; RemovedSections = 0; RemovedKeys = 0; MissingPaths = @(); Message = '' }
    try {
        if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            $res.Message = '主题文件不存在，无需修复'
            return [pscustomobject]$res
        }
        $res.Exists = $true
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $codec = Get-ThemeTextCodec $bytes
        $san = Get-SanitizedThemeText ([string]$codec.Text)
        if ($san.RemovedSections -eq 0 -and $san.RemovedKeys -eq 0) {
            $res.Message = '主题文件格式正常，无需修复'
            return [pscustomobject]$res
        }
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $backup = $Path + '.bak-' + $stamp
        if (-not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $Path -Destination $backup -Force }
        $res.Backup = $backup
        $tmp = $Path + '.tmp'
        [System.IO.File]::WriteAllBytes($tmp, (Convert-ThemeTextToBytes ([string]$san.Text) ([string]$codec.Kind)))
        try { [System.IO.File]::Replace($tmp, $Path, $null) }
        catch { [System.IO.File]::Copy($tmp, $Path, $true); Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        $res.Repaired = $true
        $res.RemovedSections = [int]$san.RemovedSections
        $res.RemovedKeys = [int]$san.RemovedKeys
        $res.MissingPaths = @(Get-ThemeMissingPaths ([string]$san.Text) ([string]$codec.Kind))
        $res.Message = ('已修复主题文件：移除非标准 .A/.W 段 ' + $san.RemovedSections + ' 个、乱码项 ' + $san.RemovedKeys + ' 个')
        Write-AppLog 'INFO' (($(if ($Quiet) { '自动修复主题文件：' } else { '' })) + $res.Message + '（备份：' + $backup + '）')
    }
    catch {
        $res.Ok = $false
        $res.Message = '修复主题文件失败：' + $_.Exception.Message
        Write-AppLog 'ERROR' $res.Message
    }
    return [pscustomobject]$res
}

# 仅写入注册表（需要管理员）；资源管理器刷新由非提权 UI 进程执行，避免重启出管理员权限的 explorer.exe
function Set-StyleRegistry([string]$id) {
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
    # 应用图标后顺带体检主题文件：被第三方美化工具写成非标准 .A/.W 段时自动备份并修复，避免 explorer 加载 DirectUI 时崩溃
    try { if (-not $env:TXW_TEST_OUT) { [void](Repair-CustomThemeFile -Quiet) } } catch { }
}

function Restart-ExplorerAndRefresh {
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
        Write-AppLog 'WARN' '刷新资源管理器后 3 秒内未检测到资源管理器重启，继续执行'
    }
    Start-Sleep -Milliseconds 600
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

function Test-IsAdmin {
    try { return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) } catch { return $false }
}
$isAdmin = Test-IsAdmin

function Write-HelperResult([bool]$ok, [string]$action, [string]$message) {
    try {
        $dir = Split-Path -Parent $HelperResultFile
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $o = [ordered]@{ ok = $ok; action = $action; message = $message; at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }
        [System.IO.File]::WriteAllText($HelperResultFile, ($o | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { }
}

function Start-ElevatedHelper([string]$arguments) {
    try {
        $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $arguments -Wait -PassThru
        if ($p) { return [int]$p.ExitCode }
        return 1
    }
    catch {
        $canceled = $false
        $ex = $_.Exception
        while ($ex) {
            if ($ex -is [System.ComponentModel.Win32Exception] -and $ex.NativeErrorCode -eq 1223) { $canceled = $true; break }
            $ex = $ex.InnerException
        }
        if ($canceled) { Write-AppLog 'INFO' '用户取消了管理员授权' }
        else { Write-AppLog 'ERROR' ('启动管理员辅助进程失败：' + $_.Exception.Message) }
        return 1223
    }
}

function Get-HelpText {
    $rel = 'https://github.com/Jinny168/vivian-tian-xiwei-style-gallery/releases/latest'
    return @(
        '田曦薇 · 风格馆 使用帮助',
        '',
        '【图标模式】点击任意图标卡片即可切换；切换时 Windows 会弹出管理员授权窗口，仅用于写入图标注册表，界面本身以普通权限运行。',
        '【壁纸模式】点击左侧壁纸卡片选择套图，右侧可切换同套图片并设为桌面 / 锁屏 / 同时设置。',
        '【壁纸库】完整发行包已内置壁纸库（程序目录\田曦薇壁纸库），解压后打开即可使用；如使用精简版或需更换素材，可点击底栏「导入壁纸库」选择分享包 ZIP 或已解压文件夹，应用会自动解压到「图片\田曦薇壁纸库」并重新载入界面。',
        '【快捷键】Ctrl+F 或 Ctrl+E 聚焦搜索；Esc 先清空搜索再关闭窗口；F5 随机推荐；壁纸模式下 ←/→ 切换同套图片。',
        '【数据位置】设置与日志位于 %LOCALAPPDATA%\TianXiweiStyleGallery；壁纸库优先使用程序内置完整版，其次使用「图片\田曦薇壁纸库」。',
        '【主题体检】启动或切换图标时会自动检查系统主题文件 Custom.theme；若被第三方美化工具写成非标准 .A/.W 段，会自动备份并修复（也可用 -RepairTheme 手动执行）。',
        '【下载】最新完整发行包（已内嵌壁纸库）：' + $rel
    ) -join "`n"
}

function Invoke-StyleChange([string]$id) {
    if (-not $isAdmin) {
        $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -Apply "' + $id + '" -RegistryOnly'
        $code = Start-ElevatedHelper $arg
        if ($code -eq 1223) { throw '已取消管理员授权，图标风格未更改' }
        if ($code -ne 0) { throw ('管理员辅助进程未完成（退出码 ' + $code + '），图标风格未更改') }
    }
    else {
        Set-StyleRegistry $id
    }
    Restart-ExplorerAndRefresh
}

# ---- CLI ----
if ($List) {
    Write-Output ("共 {0} 套可选风格：" -f $script:PackDefs.Count)
    foreach ($p in $script:PackDefs) { Write-Output ("{0}`t{1}`t{2}" -f $p.Id, $p.CatName, $p.Name) }
    exit 0
}

# 参数校验：提权拼接命令行前先拒绝引号/换行等危险字符，避免参数注入或错误放大
if ($Apply -and $Apply -match '["\r\n]') { throw '参数 -Apply 包含非法字符（引号或换行）' }
if ($SetLock -and $SetLock -match '["\r\n]') { throw '参数 -SetLock 包含非法字符（引号或换行）' }
if ($ImportWallpaper -and $ImportWallpaper -match '["\r\n]') { throw '参数 -ImportWallpaper 包含非法字符（引号或换行）' }
if ($Snapshot -and $Apply) { throw '参数 -Snapshot 与 -Apply 不能同时使用' }
if ($Snapshot -and $SetLock) { throw '参数 -Snapshot 与 -SetLock 不能同时使用' }
if ($Apply -and $SetLock) { throw '参数 -Apply 与 -SetLock 不能同时使用' }
if ($ImportWallpaper -and ($Apply -or $SetLock -or $Snapshot)) { throw '参数 -ImportWallpaper 不能与其他操作同时使用' }
if ($Doctor -and ($Apply -or $SetLock -or $ImportWallpaper -or $Snapshot)) { throw '参数 -Doctor 不能与其他操作同时使用' }
if ($RegistryOnly -and -not $Apply) { throw '参数 -RegistryOnly 只能与 -Apply 一起使用' }
if ($RepairTheme -and ($Apply -or $SetLock -or $ImportWallpaper -or $Snapshot -or $Doctor)) { throw '参数 -RepairTheme 不能与其他操作同时使用' }
if ($SnapMode -notmatch '^(icons|wall)$') { throw '参数 -SnapMode 只能是 icons 或 wall' }
if ($SnapFilter -and $SnapFilter -notmatch '^(ALL|D|P|HD|L)$') { throw '参数 -SnapFilter 只能是 ALL / D / P / HD / L' }
if ($SnapSet -and $SnapSet -notmatch '^[A-Za-z0-9_-]+$') { throw '参数 -SnapSet 只能是字母、数字、下划线或连字符' }
if ($WallpaperDir -and $WallpaperDir -match '["\r\n]') { throw '参数 -WallpaperDir 包含非法字符（引号或换行）' }

if ($Doctor) {
    $adminLabel = if ($isAdmin) { '是（当前终端已提权；通常双击启动时界面为普通权限）' } else { '否' }
    $libState = if (Test-WallpaperLibRoot $WallpaperLib) { '正常' } elseif (Test-Path -LiteralPath $WallpaperLib) { '目录存在但缺少 00_总览\壁纸库清单.json' } else { '未找到' }
    $libSource = if (Test-WallpaperLibIsBundled $WallpaperLib) {
        if (Test-WallpaperLibRoot $WallpaperLib) { '程序内置（完整版）' } else { '程序内置（未找到）' }
    } elseif (Test-WallpaperLibRoot $WallpaperLib) { '外部或自定义路径' } else { '未找到' }
    $themeHealth = Test-CustomThemeHealth
    $themeLine = '主题文件：' + $themeHealth.Message + $(if ($themeHealth.Exists) { '（' + $themeHealth.Path + '）' } else { '' })
    $lines = @(
        ('田曦薇 · 风格馆 v' + $script:AppVersion),
        ('PowerShell：' + $PSVersionTable.PSVersion.ToString() + ' / CLR ' + [Environment]::Version.ToString()),
        ('操作系统：' + [Environment]::OSVersion.VersionString),
        ('当前是否管理员：' + $adminLabel),
        ('程序目录：' + $Root),
        ('壁纸库路径：' + $WallpaperLib),
        ('壁纸库来源：' + $libSource),
        ('壁纸库状态：' + $libState + '（' + $script:WallSets.Count + ' 套 / ' + $script:WallTotalImages + ' 张）'),
        $themeLine,
        ('设置文件：' + $SettingsFile),
        ('日志文件：' + $LogFile)
    )
    Write-Output ($lines -join "`n")
    exit 0
}

if ($RepairTheme) {
    $r = Repair-CustomThemeFile
    $missText = if (@($r.MissingPaths).Count -gt 0) { (@($r.MissingPaths) -join '；') } else { '无' }
    $outLines = @(
        ('主题文件：' + $r.Path),
        ('修复结果：' + $r.Message),
        ('移除非标准段：' + $r.RemovedSections + '；移除乱码项：' + $r.RemovedKeys),
        ('备份：' + $(if ($r.Backup) { $r.Backup } else { '（无）' })),
        ('缺失资源：' + $missText)
    )
    Write-Output ($outLines -join "`n")
    if ($r.Ok) { exit 0 } else { exit 1 }
}

if ($ImportWallpaper) {
    try {
        $imported = Import-WallpaperInput $ImportWallpaper
        $script:Config.wallpaperLib = $imported
        Write-SettingsFile $SettingsFile $script:Config
        Write-AppLog 'INFO' ('命令行导入壁纸库：' + $imported)
        Write-Output ('已导入壁纸库：' + $imported)
        exit 0
    }
    catch {
        Write-AppLog 'ERROR' ('命令行导入壁纸库失败：' + $_.Exception.Message)
        Write-Output ('导入失败：' + $_.Exception.Message)
        exit 1
    }
}

if ($SetLock) {
    # 提权辅助进程的工作目录可能不同于父进程，先解析为绝对路径再校验与传递
    try { $SetLock = [System.IO.Path]::GetFullPath($SetLock) } catch { }
    if (-not (Test-Path -LiteralPath $SetLock -PathType Leaf)) { throw ('找不到锁屏壁纸文件：' + $SetLock) }
    if (-not $isAdmin) {
        $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -SetLock "' + $SetLock + '"'
        $code = Start-ElevatedHelper $arg
        exit $code
    }
    try {
        $dest = Set-LockScreenWallpaper $SetLock
        Write-HelperResult $true 'lock' $dest
        Write-AppLog 'INFO' ('锁屏壁纸已更新（辅助进程）：' + $SetLock)
        exit 0
    }
    catch {
        Write-HelperResult $false 'lock' $_.Exception.Message
        Write-AppLog 'ERROR' ('设置锁屏壁纸失败（辅助进程）：' + $_.Exception.Message)
        exit 1
    }
}

if ($Apply) {
    $rid = Resolve-StyleId $Apply
    if (-not $isAdmin) {
        # 普通权限父进程：仅注册表写入交给管理员辅助进程，资源管理器重启仍以普通权限执行
        $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -Apply "' + $rid + '" -RegistryOnly'
        $code = Start-ElevatedHelper $arg
        if ($code -ne 0) { exit $code }
        if (-not $RegistryOnly) { Restart-ExplorerAndRefresh }
    }
    else {
        Set-StyleRegistry $rid
        if (-not $RegistryOnly) { Restart-ExplorerAndRefresh }
    }
    Write-AppLog 'INFO' ('命令行切换图标风格：' + $rid)
    if (-not $RegistryOnly) { Write-Output ('已切换：' + $rid + ' ' + (Get-StyleDisplayName $rid)) }
    exit 0
}

# GUI 启动静默体检主题文件：上次被第三方美化工具写成非标准 .A/.W 段时自动备份并修复（测试钩子模式跳过）
if (-not $env:TXW_TEST_OUT) {
    try {
        $th0 = Test-CustomThemeHealth
        if ($th0.Exists -and -not $th0.Healthy) { [void](Repair-CustomThemeFile -Quiet) }
    }
    catch { }
}

# =====================================================================
#  GUI v3.0 — 奶油白 × 玫瑰粉 清爽画廊风
# =====================================================================
if (-not ('TxwNative' -as [type])) {
    Add-Type -IgnoreWarnings -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class TxwNative {
    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, string lParam);
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")]
    public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")]
    public static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")]
    public static extern uint GetDpiForSystem();
    [DllImport("user32.dll")]
    public static extern IntPtr MonitorFromPoint(POINT pt, uint flags);
    [DllImport("shcore.dll")]
    public static extern int GetDpiForMonitor(IntPtr hmon, int dpiType, out uint dpiX, out uint dpiY);
    public static int GetDpiAtPoint(int x, int y) {
        try {
            POINT pt; pt.X = x; pt.Y = y;
            IntPtr mon = MonitorFromPoint(pt, 2);
            if (mon != IntPtr.Zero) {
                uint dx, dy;
                if (GetDpiForMonitor(mon, 0, out dx, out dy) == 0 && dx > 0) return (int)dx;
            }
        } catch { }
        return 0;
    }
    public static int SafeWindowDpi(IntPtr h) {
        try { uint d = GetDpiForWindow(h); return (int)d; } catch { return 0; }
    }
    public static int SafeSystemDpi() {
        try { uint d = GetDpiForSystem(); return (int)d; } catch { return 0; }
    }
}
'@
}
# 优先 PerMonitorV2（Windows 10 1703+）：每个显示器按自身 DPI 渲染；旧系统回退进程级 DPI 感知
$script:DpiApi = 'legacy'
$pmv2Ok = $false
try { $pmv2Ok = [TxwNative]::SetProcessDpiAwarenessContext([IntPtr](-4)) } catch { $pmv2Ok = $false }
if ($pmv2Ok) { $script:DpiApi = 'permonitorv2' }
else {
    try { [void][TxwNative]::SetProcessDPIAware() } catch { }
    $script:DpiApi = 'system'
}
# 先声明进程 DPI 感知，再加载 WinForms/Drawing，避免框架提前初始化默认 DPI 上下文
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$script:DpiScale = 1.0
$script:StartupDpi = 96
$dpiResolved = 0
# 若保存过窗口位置，按窗口中心所在显示器取目标 DPI（混合 DPI 多屏也按所在屏构建界面）
if ($script:Config -and $script:Config.window) {
    try {
        $ptX = [int]($script:Config.window.x + ($script:Config.window.w / 2))
        $ptY = [int]($script:Config.window.y + ($script:Config.window.h / 2))
        $dpiResolved = [TxwNative]::GetDpiAtPoint($ptX, $ptY)
    }
    catch { $dpiResolved = 0 }
}
if ($dpiResolved -lt 96) {
    try { $dpiResolved = [TxwNative]::SafeSystemDpi() } catch { $dpiResolved = 0 }
}
if ($dpiResolved -lt 96) {
    try {
        $dpiGraphics = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
        $dpiResolved = [int]$dpiGraphics.DpiX
        $dpiGraphics.Dispose()
    }
    catch { $dpiResolved = 96 }
}
if ($dpiResolved -lt 96 -or $dpiResolved -gt 384) { $dpiResolved = 96 }
$script:StartupDpi = [int]$dpiResolved
$script:DpiScale = [Math]::Round($dpiResolved / 96.0, 2)
if ($script:DpiScale -lt 1.0) { $script:DpiScale = 1.0 }
$script:StartupDpiScale = $script:DpiScale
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
$script:Importing = $false
$script:ModalDialogOpen = $false
$script:Mode = 'icons'

$form = New-Object System.Windows.Forms.Form
$form.Text = '田曦薇 · 风格馆'
$form.ClientSize = New-DpiSize 1260 840
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$targetWa = $wa
$form.MinimumSize = New-DpiSize 1120 720
# 以 96 DPI 逻辑像素计算窗口尺寸，再统一乘以当前 DPI 缩放系数
$waLogicalW = [double]$wa.Width / $script:DpiScale
$waLogicalH = [double]$wa.Height / $script:DpiScale
$fitH = [Math]::Min(840, [Math]::Max(700, $waLogicalH - 50))
$fitW = [Math]::Min(1260, [Math]::Max(1120, $waLogicalW - 60))
$form.ClientSize = New-DpiSize $fitW $fitH
$form.StartPosition = 'CenterScreen'
$script:FormRef = $form
$script:RestoreMaximized = $false
if ($script:SettingsAllowed -and $script:Config.window) {
    try {
        $swin = $script:Config.window
        $rect = New-Object System.Drawing.Rectangle([int]$swin.x, [int]$swin.y, [int]$swin.w, [int]$swin.h)
        $best = $null; $bestArea = 0
        foreach ($sc in [System.Windows.Forms.Screen]::AllScreens) {
            $inter = [System.Drawing.Rectangle]::Intersect($rect, $sc.WorkingArea)
            if ($inter.Width -gt 0 -and $inter.Height -gt 0) {
                $area = $inter.Width * $inter.Height
                if ($area -gt $bestArea) { $bestArea = $area; $best = $sc }
            }
        }
        if ($best) {
            $wa2 = $best.WorkingArea
            $targetWa = $wa2
            $rw = [Math]::Min([Math]::Max((Get-DpiPx 1120), [int]$swin.w), $wa2.Width)
            $rh = [Math]::Min([Math]::Max((Get-DpiPx 720), [int]$swin.h), $wa2.Height)
            $rx = [int]$swin.x
            if ($rx -gt ($wa2.Right - (Get-DpiPx 120))) { $rx = $wa2.Right - (Get-DpiPx 120) }
            if ($rx -lt ($wa2.Left - ($rw - (Get-DpiPx 120)))) { $rx = $wa2.Left - ($rw - (Get-DpiPx 120)) }
            $ry = [int]$swin.y
            if ($ry -lt $wa2.Top) { $ry = $wa2.Top }
            if ($ry -gt ($wa2.Bottom - (Get-DpiPx 80))) { $ry = $wa2.Bottom - (Get-DpiPx 80) }
            $form.StartPosition = 'Manual'
            $form.Location = New-Object System.Drawing.Point($rx, $ry)
            $form.Size = New-Object System.Drawing.Size($rw, $rh)
            $script:RestoreMaximized = [bool]$swin.maximized
        }
    }
    catch { Write-AppLog 'WARN' ('恢复窗口位置失败：' + $_.Exception.Message) }
}
# 小屏 / 高缩放兜底：最小尺寸不得超过所在显示器工作区，避免窗口比屏幕还大导致底栏和按钮不可见
try {
    $minW = [Math]::Min((Get-DpiPx 1120), [int]$targetWa.Width)
    $minH = [Math]::Min((Get-DpiPx 720), [int]$targetWa.Height)
    if ($minW -ge 320 -and $minH -ge 240) { $form.MinimumSize = New-Object System.Drawing.Size($minW, $minH) }
}
catch { }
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
$tip.SetToolTip($btnWallDir, '打开壁纸库文件夹（缺失时可导入）')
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
$status.Anchor = 'Top, Left, Right'  # 窗口缩窄时状态文本自动让位给右侧入口，避免与「使用帮助 / 导入壁纸库」重叠
$statusBar.Controls.Add($status)

# 底部常驻入口：使用帮助 / 导入壁纸库 / 素材声明；与左侧状态文本和右侧计数保持固定间距
$lblHelp = New-Object System.Windows.Forms.Label
$lblHelp.Text = '使用帮助'
$lblHelp.AutoSize = $false
$lblHelp.BackColor = [System.Drawing.Color]::Transparent
$lblHelp.ForeColor = $C_SubText
$lblHelp.Font = Get-UIFont 8.5 ([System.Drawing.FontStyle]::Bold)
$lblHelp.TextAlign = 'MiddleCenter'
$lblHelp.Anchor = 'Top, Right'
$lblHelp.Location = New-DpiPoint 772 9
$lblHelp.Size = New-DpiSize 56 22
$lblHelp.Cursor = [System.Windows.Forms.Cursors]::Hand
$tip.SetToolTip($lblHelp, '查看快捷键、壁纸库导入与数据位置说明')
$statusBar.Controls.Add($lblHelp)

$lblImport = New-Object System.Windows.Forms.Label
$lblImport.Text = '导入壁纸库'
$lblImport.AutoSize = $false
$lblImport.BackColor = [System.Drawing.Color]::Transparent
$lblImport.ForeColor = $C_Accent
$lblImport.Font = Get-UIFont 8.5 ([System.Drawing.FontStyle]::Bold)
$lblImport.TextAlign = 'MiddleCenter'
$lblImport.Anchor = 'Top, Right'
$lblImport.Location = New-DpiPoint 836 9
$lblImport.Size = New-DpiSize 84 22
$lblImport.Cursor = [System.Windows.Forms.Cursors]::Hand
$tip.SetToolTip($lblImport, '导入下载的壁纸库分享包 ZIP（缺失时可在空状态选择已解压文件夹）')
$statusBar.Controls.Add($lblImport)

# 底部常驻「素材声明」入口：随时可查看壁纸库版权与个人使用边界
$lblNotice = New-Object System.Windows.Forms.Label
$lblNotice.Text = '素材声明'
$lblNotice.AutoSize = $false
$lblNotice.BackColor = [System.Drawing.Color]::Transparent
$lblNotice.ForeColor = $C_Accent
$lblNotice.Font = Get-UIFont 8.5 ([System.Drawing.FontStyle]::Bold)
$lblNotice.TextAlign = 'MiddleCenter'
$lblNotice.Anchor = 'Top, Right'
$lblNotice.Location = New-DpiPoint 928 9
$lblNotice.Size = New-DpiSize 64 22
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

# 壁纸库缺失时的引导按钮（普通搜索无结果时不显示）
$btnEmptyImportZip = New-PillButton '导入分享包 ZIP' 74 114 140 30 'primary'
$btnEmptyPickFolder = New-PillButton '选择已解压文件夹' 226 114 140 30 'ghost'
$btnEmptyImportZip.Visible = $false
$btnEmptyPickFolder.Visible = $false
$btnEmptyImportZip.Add_Click({ try { Invoke-ImportZipDialog } catch { Write-AppLog 'ERROR' ('打开导入对话框失败：' + $_.Exception.Message) } })
$btnEmptyPickFolder.Add_Click({ try { Invoke-ImportFolderDialog } catch { Write-AppLog 'ERROR' ('打开文件夹选择对话框失败：' + $_.Exception.Message) } })
$emptyPanel.Controls.AddRange(@($btnEmptyImportZip, $btnEmptyPickFolder))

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
function Show-EmptyState([string]$title, [string]$hint = '', [switch]$LibraryActions) {
    $lblEmptyTitle.Text = $title
    $lblEmptyHint.Text = $hint
    if ($LibraryActions) {
        $emptyPanel.Size = New-DpiSize 440 160
        $lblEmptyHint.Location = New-DpiPoint 16 62
        $lblEmptyHint.Size = New-DpiSize 408 40
    }
    else {
        $emptyPanel.Size = New-DpiSize 440 112
        $lblEmptyHint.Location = New-DpiPoint 16 64
        $lblEmptyHint.Size = New-DpiSize 408 22
    }
    Set-RoundRegion $emptyPanel (Get-DpiPx 20)  # 面板高度在 112/160 间切换，必须同步重建圆角 Region，否则底部按钮会被旧 Region 裁掉
    $btnEmptyImportZip.Visible = [bool]$LibraryActions
    $btnEmptyPickFolder.Visible = [bool]$LibraryActions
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
            Save-AppSettings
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
        Invoke-StyleChange $id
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

function Invoke-SetLockAsAdmin([string]$src) {
    if (-not $src -or -not (Test-Path -LiteralPath $src -PathType Leaf)) { throw '锁屏壁纸文件不存在' }
    if ($isAdmin) { [void](Set-LockScreenWallpaper $src); return }
    try { if (Test-Path -LiteralPath $HelperResultFile) { Remove-Item -LiteralPath $HelperResultFile -Force -ErrorAction SilentlyContinue } } catch { }
    $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSCommandPath + '" -SetLock "' + $src + '"'
    $code = Start-ElevatedHelper $arg
    if ($code -eq 1223) { throw '已取消管理员授权，锁屏壁纸未更改' }
    $res = $null
    try {
        if (Test-Path -LiteralPath $HelperResultFile) {
            $res = Get-Content -LiteralPath $HelperResultFile -Raw -Encoding UTF8 | ConvertFrom-Json
        }
    }
    catch { }
    if ($code -eq 0) { return }  # 退出码 0 即表示辅助进程已完成锁屏写入；结果文件仅用于补充失败原因
    $msg = '管理员辅助进程未完成（退出码 ' + $code + '）'
    if ($res -and $res.message) { $msg = [string]$res.message }
    throw ('设置锁屏失败：' + $msg)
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
            if ($c.UsageBadge.Width -ne $w) {
                $c.UsageBadge.Width = $w
                if ($c.UsageBadge.Visible) { Set-RoundRegion $c.UsageBadge (Get-DpiPx 9) }
            }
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
            Invoke-SetLockAsAdmin $script:SelFullPath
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
        if ($script:Mode -eq 'wall') { Show-EmptyState '未找到壁纸库' '可直接导入下载的分享包 ZIP，或选择已解压的壁纸库文件夹' -LibraryActions }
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
            Save-AppSettings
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
    try { if ($emptyPanel -and $emptyPanel.Visible -and $script:Mode -eq 'wall') { Set-EmptyStatePos } } catch { }  # 布局更新后重新居中空状态卡片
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
    Save-AppSettings
}

# ---------- 壁纸库导入（应用内一键完成） ----------
function Get-ImportSeedDir {
    try {
        $dl = Join-Path $env:USERPROFILE 'Downloads'
        if ($dl -and (Test-Path -LiteralPath $dl)) { return $dl }
    }
    catch { }
    try { $pics = [Environment]::GetFolderPath('MyPictures'); if ($pics -and (Test-Path -LiteralPath $pics)) { return $pics } } catch { }
    return $Root
}
function Restart-GalleryUiAfterSettingChange {
    try { Save-AppSettings -WithWindow } catch { }
    $arg = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $PSCommandPath + '"'
    Write-AppLog 'INFO' '壁纸库已更新，正在以普通权限重新载入界面'
    Start-Process -FilePath 'powershell.exe' -ArgumentList $arg | Out-Null
    $form.Close()
}
function Complete-WallpaperImport([string]$rootPath) {
    $script:Config.wallpaperLib = $rootPath
    # 导入完成后自动进入壁纸模式并回到「全部」，避免旧筛选在新壁纸库上无结果
    $script:Mode = 'wall'
    $script:WallFilter = 'ALL'
    $script:SelSid = ''
    $script:Config.lastWallSet = ''
    Save-AppSettings -WithWindow
    $status.ForeColor = $C_Green
    $status.Text = '✓ 壁纸库已就绪，正在重新载入界面…'
    [System.Windows.Forms.Application]::DoEvents()
    Restart-GalleryUiAfterSettingChange
}
function Invoke-ImportSelectedPath([string]$sel) {
    if (-not $sel -or $script:Importing) { return }
    $script:Importing = $true
    try {
        $status.ForeColor = $C_Amber
        $status.Text = '正在准备壁纸库，请稍候…'
        [System.Windows.Forms.Application]::DoEvents()
        $cb = {
            param($done, $total)
            try {
                $status.ForeColor = $C_Amber
                $status.Text = ('正在解压壁纸库… ' + $done + ' / ' + $total)
                [System.Windows.Forms.Application]::DoEvents()
            }
            catch { }
        }
        $root = Import-WallpaperInput $sel $cb
        $script:Importing = $false
        Write-AppLog 'INFO' ('导入壁纸库：' + $sel + ' → ' + $root)
        Complete-WallpaperImport $root
    }
    catch {
        $script:Importing = $false
        Write-AppLog 'ERROR' ('导入壁纸库失败：' + $_.Exception.Message)
        $status.ForeColor = $C_Red
        $status.Text = '导入失败：' + $_.Exception.Message
        try {
            $script:ModalDialogOpen = $true
            [void][System.Windows.Forms.MessageBox]::Show($form, ('导入壁纸库失败：' + "`n" + $_.Exception.Message), '导入壁纸库', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
        }
        catch { }
        finally { $script:ModalDialogOpen = $false }
    }
    finally { $script:Importing = $false }
}
function Invoke-ImportZipDialog {
    if ($script:Importing) { return }
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = '选择壁纸库分享包 ZIP'
    $dlg.Filter = '壁纸库分享包 (*.zip)|*.zip|所有文件 (*.*)|*.*'
    $dlg.CheckFileExists = $true
    $dlg.Multiselect = $false
    $dlg.InitialDirectory = Get-ImportSeedDir
    $res = [System.Windows.Forms.DialogResult]::Cancel
    $sel = ''
    $script:ModalDialogOpen = $true
    try {
        $res = $dlg.ShowDialog($form)
        if ($res -eq [System.Windows.Forms.DialogResult]::OK) { $sel = $dlg.FileName }
    }
    finally { $dlg.Dispose(); $script:ModalDialogOpen = $false }
    if ($res -ne [System.Windows.Forms.DialogResult]::OK -or -not $sel) { return }
    $pics = ''
    try { $pics = [Environment]::GetFolderPath('MyPictures') } catch { }
    if ($pics) {
        $target = Join-Path $pics '田曦薇壁纸库'
        if (Test-Path -LiteralPath $target) {
            $ans = [System.Windows.Forms.DialogResult]::No
            $script:ModalDialogOpen = $true
            try { $ans = [System.Windows.Forms.MessageBox]::Show($form, ('导入将替换「图片\田曦薇壁纸库」现有壁纸库（约 865 MB，视磁盘速度需数秒至数十秒；旧库会先备份，失败自动回滚）。' + "`n`n是否继续？"), '导入壁纸库', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question) }
            finally { $script:ModalDialogOpen = $false }
            if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        }
    }
    Invoke-ImportSelectedPath $sel
}
function Invoke-ImportFolderDialog {
    if ($script:Importing) { return }
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择已解压的壁纸库文件夹（需包含 00_总览\壁纸库清单.json）'
    $dlg.ShowNewFolderButton = $false
    try { $dlg.SelectedPath = Get-ImportSeedDir } catch { }
    $script:ModalDialogOpen = $true
    try {
        if ($dlg.ShowDialog($form) -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $sel = $dlg.SelectedPath
    }
    finally { $dlg.Dispose(); $script:ModalDialogOpen = $false }
    Invoke-ImportSelectedPath $sel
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
            Set-Mode 'wall'
            $status.ForeColor = $C_Amber
            $status.Text = '未找到壁纸库：可点击「导入壁纸库」选择分享包 ZIP 或已解压文件夹'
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
$lblHelp.Add_Click({
        try {
            $script:ModalDialogOpen = $true
            [void][System.Windows.Forms.MessageBox]::Show($form, (Get-HelpText), '使用帮助', [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
        }
        catch { Write-AppLog 'WARN' ('打开使用帮助失败：' + $_.Exception.Message) }
        finally { $script:ModalDialogOpen = $false }
    })
$lblImport.Add_Click({
        try { Invoke-ImportZipDialog } catch { Write-AppLog 'ERROR' ('打开导入对话框失败：' + $_.Exception.Message) }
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
$script:SettingsSaveTimer = New-Object System.Windows.Forms.Timer
$script:SettingsSaveTimer.Interval = 600
$script:SettingsSaveTimer.Add_Tick({
        try {
            $script:SettingsSaveTimer.Stop()
            Save-AppSettings -WithWindow
        }
        catch { }
    })
$script:DpiWatchTimer = New-Object System.Windows.Forms.Timer
$script:DpiWatchTimer.Interval = 350
$script:DpiMismatchTicks = 0
$script:RestartingForDpi = $false
function Restart-GalleryUiForDpi([int]$newDpi) {
    if ($script:RestartingForDpi) { return }
    $now = Get-Date
    if ($script:Config.dpiRestartAt) {
        try {
            $last = [datetime]::Parse([string]$script:Config.dpiRestartAt)
            if (([TimeSpan]($now - $last)).TotalSeconds -lt 6) {
                Write-AppLog 'WARN' ('DPI 重建防循环保护：' + $script:Config.dpiRestartAt)
                $script:StartupDpiScale = [Math]::Round($newDpi / 96.0, 2)
                return
            }
        }
        catch { }
    }
    $script:RestartingForDpi = $true
    try {
        $script:DpiWatchTimer.Stop()
        $script:SettingsSaveTimer.Stop()
        $script:Config.dpiRestartAt = $now.ToString('o')
        Save-AppSettings -WithWindow
        $arg = '-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + $PSCommandPath + '"'
        if ($script:ExplicitWallpaperDir) {
            # 末尾反斜杠在 Windows 命令行引号前必须加倍，否则会转义闭合引号
            $wdirArg = ([string]$script:ExplicitWallpaperDir) -replace '(\\+)$', '$1$1'
            $arg += (' -WallpaperDir "' + $wdirArg + '"')
        }
        Write-AppLog 'INFO' ('检测到跨显示器 DPI 变化 ' + $script:StartupDpi + ' → ' + $newDpi + '，正在按新 DPI 重建界面')
        Start-Process -FilePath 'powershell.exe' -ArgumentList $arg | Out-Null
        $form.Close()
    }
    catch {
        $script:RestartingForDpi = $false
        Write-AppLog 'ERROR' ('按新 DPI 重建界面失败：' + $_.Exception.Message)
    }
}
$script:DpiWatchTimer.Add_Tick({
        try {
            if ($script:RestartingForDpi -or $script:SnapshotPath -or -not $form.Visible -or $script:Importing) { return }
            if ($script:ModalDialogOpen) { $script:DpiMismatchTicks = 0; return }  # 模态对话框打开期间延后重建，关闭后再检测
            if ($form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { return }
            if ([System.Windows.Forms.Control]::MouseButtons -ne [System.Windows.Forms.MouseButtons]::None) { $script:DpiMismatchTicks = 0; return }  # 拖动中不重建，松手后再检测
            $curDpi = 0
            try { $curDpi = [TxwNative]::SafeWindowDpi($form.Handle) } catch { $curDpi = 0 }
            if ($curDpi -lt 96 -or $curDpi -gt 384) { return }
            $curScale = [Math]::Round($curDpi / 96.0, 2)
            if ([Math]::Abs($curScale - $script:StartupDpiScale) -gt 0.01) {
                $script:DpiMismatchTicks++
                if ($script:DpiMismatchTicks -ge 2) {
                    $script:DpiMismatchTicks = 0
                    Restart-GalleryUiForDpi $curDpi
                }
            }
            else { $script:DpiMismatchTicks = 0 }
        }
        catch { }
    })
$form.Add_Move({
        try { $script:SettingsSaveTimer.Stop(); $script:SettingsSaveTimer.Start() } catch { }
    })
$form.Add_Resize({
        try {
            if ($emptyPanel.Visible) { Set-EmptyStatePos }
            $script:LayoutTimer.Stop()
            $script:LayoutTimer.Start()
            $script:SettingsSaveTimer.Stop()
            $script:SettingsSaveTimer.Start()
        }
        catch { }
    })
$form.Add_FormClosing({
        param($s, $e)
        if ($script:Importing) { try { $e.Cancel = $true } catch { }; return }
        try { $script:DpiWatchTimer.Stop(); $script:SettingsSaveTimer.Stop(); $script:LayoutTimer.Stop(); $script:WallWarmTimer.Stop() } catch { }
        if (-not $script:SnapshotPath) { try { Save-AppSettings -WithWindow } catch { } }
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
            if ($script:SnapshotPath -and $script:SnapMode -eq 'wall') {
                Set-Mode 'wall'
                if ($script:SnapFilter) {
                    $script:WallFilter = [string]$script:SnapFilter
                    Update-TabStyles $script:WallTabButtons $script:WallFilter
                    Update-WallFilter
                }
                if ($script:SnapSet) { Select-WallSet $script:SnapSet }
            }
            elseif ($script:SnapshotPath) {
                Set-Mode 'icons'
            }
            else {
                if ($script:SettingsAllowed) {
                    if ($script:Config.iconFilter) {
                        $script:Filter = [string]$script:Config.iconFilter
                        Update-TabStyles $script:TabButtons $script:Filter
                    }
                    if ($script:Config.wallFilter) {
                        $script:WallFilter = [string]$script:Config.wallFilter
                        Update-TabStyles $script:WallTabButtons $script:WallFilter
                    }
                }
                $startMode = 'icons'
                if ($script:SettingsAllowed -and [string]$script:Config.mode -eq 'wall') { $startMode = 'wall' }
                $savedLastSet = ''
                if ($script:SettingsAllowed) { $savedLastSet = [string]$script:Config.lastWallSet }
                Set-Mode $startMode
                if ($script:SettingsAllowed -and $startMode -eq 'wall' -and $savedLastSet) {
                    $savedCard = @($script:WallCards | Where-Object { $_.Id -eq $savedLastSet }) | Select-Object -First 1
                    if ($savedCard -and $savedCard.Panel.Visible) { Select-WallSet $savedLastSet }
                }
                if ($script:RestoreMaximized) { try { $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized } catch { } }
            }
            # 图标模式下空闲预热壁纸卡片（分片，不阻塞操作）；快照模式无需预热
            if ($script:Mode -eq 'icons' -and -not $script:SnapshotPath) { try { $script:WallWarmTimer.Start() } catch { } }
            [System.Windows.Forms.Application]::DoEvents()
            if (-not $script:SnapshotPath -and $script:SettingsAllowed) { try { $script:DpiWatchTimer.Start() } catch { } }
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