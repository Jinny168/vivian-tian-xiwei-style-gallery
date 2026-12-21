#requires -Version 5.1
<#
  田曦薇 · 风格馆 —— 自动化回归测试
  用法：powershell -NoProfile -ExecutionPolicy Bypass -STA -File .\回归测试.ps1
  说明：
    · 静态检查：BOM / 语法 / 规范残留；
    · -List 命令行自检；
    · 运行时功能测试：把一段断言钩子注入临时副本（%TEMP%），在真实窗体上检查
      懒加载、空闲预热、筛选/搜索计数、空状态卡片、预览缩放与 LRU 缓存、锁屏短名、
      字体/圆角缓存、模式往返等；不调用任何会改动系统壁纸 / 图标 / 注册表的操作；
    · 产物：测试\测试结果.json、测试\截图\*.png（屏幕截图：空状态卡片）。
#>
param(
    [switch]$KeepTemp
)
$ErrorActionPreference = 'Stop'
$TestDir = $PSScriptRoot
$Root = Split-Path -Parent $TestDir
$Main = Join-Path $Root '图标风格切换器_v2.ps1'
$ShotDir = Join-Path $TestDir '截图'
if (-not (Test-Path -LiteralPath $ShotDir)) { New-Item -ItemType Directory -Path $ShotDir -Force | Out-Null }
$JsonOut = Join-Path $TestDir '测试结果.json'

$script:Items = New-Object System.Collections.ArrayList
function Add-Item([string]$group, [string]$name, [bool]$pass, [string]$detail = '') {
    [void]$script:Items.Add([pscustomobject]@{ Group = $group; Name = $name; Pass = [bool]$pass; Detail = [string]$detail })
}

# ============ 1. 静态检查 ============
$bytes = [System.IO.File]::ReadAllBytes($Main)
$hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
Add-Item '静态' 'UTF-8 BOM 编码' $hasBom ('{0} bytes' -f $bytes.Length)

$src = [System.IO.File]::ReadAllText($Main, [System.Text.Encoding]::UTF8)
Add-Item '静态' '换行符仅 LF（无 CRLF）' (-not $src.Contains("`r`n")) ''

$tokens = $null; $errs = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($Main, [ref]$tokens, [ref]$errs)
Add-Item '静态' 'PowerShell 语法解析 0 错误' ($errs.Count -eq 0) ("errors=" + $errs.Count)

$fontNew = ([regex]::Matches($src, 'New-Object System\.Drawing\.Font\(')).Count
Add-Item '静态' 'Font 仅通过 Get-UIFont 缓存创建' ($fontNew -eq 1) ("New-Object Font 次数=$fontNew")
Add-Item '静态' 'Get-UIFont 调用点 ≥ 25 处' (([regex]::Matches($src, 'Get-UIFont')).Count -ge 25) ("count=" + ([regex]::Matches($src, 'Get-UIFont')).Count)
Add-Item '静态' '已移除失效的「壁纸挑选浏览器」引用' (-not ($src -match '壁纸挑选')) ''
Add-Item '静态' '已移除死变量 $script:Cards' (-not ($src -match '\$script:Cards\b')) ''
Add-Item '静态' '锁屏清理不再按 LastWriteTime 误删（无 Skip 1）' (-not ($src -match 'Skip 1')) ''
Add-Item '静态' '锁屏清理保留本次副本、删除其余 TxwLock_*' ($src.Contains('Where-Object { $_.FullName -ine $dest }')) ''
Add-Item '静态' '含懒加载与空闲预热实现' ($src.Contains('function Initialize-ThemeCards') -and $src.Contains('function Initialize-WallCards') -and $src.Contains('WallWarmTimer')) ''
Add-Item '静态' '含预览缩放与 LRU 缓存' ($src.Contains('function Get-PreviewBitmap') -and $src.Contains('PreviewCacheMax')) ''
Add-Item '静态' '含壁纸状态缓存与统一刷新' ($src.Contains('function Refresh-WallState')) ''
Add-Item '静态' '含空状态卡片 Show-EmptyState' ($src.Contains('function Show-EmptyState')) ''

# 第三轮深度审计新增静态检查
Add-Item '静态' '主脚本无硬编码用户目录（C:\Users\...）' (-not ($src -match 'C:\\Users\\')) ''
Add-Item '静态' '壁纸库支持 MyPictures 已知文件夹 / TXW_WALLPAPER_LIB / -WallpaperDir' ($src.Contains("GetFolderPath('MyPictures')") -and $src.Contains('TXW_WALLPAPER_LIB') -and $src.Contains('-WallpaperDir')) ''
Add-Item '静态' '状态与日志迁移到 LocalAppData\TianXiweiStyleGallery' ($src.Contains('TianXiweiStyleGallery') -and $src.Contains('LOCALAPPDATA')) ''
Add-Item '静态' '集中日志 Write-AppLog + 256KB 轮转' ($src.Contains('function Write-AppLog') -and $src.Contains('262144') -and $src.Contains('app.log')) ''
$logKeys = @("Write-AppLog 'ERROR' ('切换图标风格失败：'", "Write-AppLog 'ERROR' ('设置壁纸失败 ['", "Write-AppLog 'WARN' ('保存壁纸状态失败：'", "Write-AppLog 'WARN' ('壁纸卡片空闲预热中断：'", "Write-AppLog 'ERROR' ('保存快照失败：'")
$logHits = @($logKeys | Where-Object { $src.Contains($_) }).Count
Add-Item '静态' '关键失败路径写入日志（风格/壁纸/状态/预热/快照）' ($logHits -eq $logKeys.Count) ("hits=$logHits/$($logKeys.Count)")
Add-Item '静态' '普通权限 UI + 按需提权辅助进程（-RegistryOnly / -SetLock）' ((-not $src.Contains('Apply-Style')) -and $src.Contains('function Set-StyleRegistry') -and $src.Contains('function Restart-ExplorerAndRefresh') -and $src.Contains('function Invoke-StyleChange') -and $src.Contains(' -RegistryOnly') -and $src.Contains('function Invoke-SetLockAsAdmin') -and $src.Contains('function Start-ElevatedHelper') -and $src.Contains('参数 -Apply 包含非法字符')) ''
Add-Item '静态' 'Esc 先清空搜索再关闭窗口 + Ctrl+E 聚焦搜索 + 清空按钮提示' ($src.Contains('搜索框有内容时 Esc 先清空搜索') -and $src.Contains('Keys]::E') -and $src.Contains('清空搜索（Esc）')) ''
Add-Item '静态' '壁纸库缺失时给出空状态、引导导入按钮与计数文案' ($src.Contains('未找到壁纸库') -and $src.Contains('-LibraryActions') -and $src.Contains('可直接导入下载的分享包 ZIP') -and $src.Contains('$btnEmptyImportZip') -and $src.Contains('壁纸库未找到')) ''
Add-Item '静态' '位图资源释放加固（Load-Bitmap finally / ImageAttributes 兜底释放）' ((($src -match '(?s)function Load-Bitmap.*?finally')) -and $src.Contains('if ($ia) { try { $ia.Dispose() } catch { } }')) ''

# v3.1.0：进程级高 DPI 感知 + 布局按 DPI 缩放 + 素材声明入口
Add-Item '静态' '声明进程级 DPI 感知并计算 DpiScale' ($src.Contains('SetProcessDPIAware') -and $src.Contains('function Get-DpiPx') -and $src.Contains('$script:DpiScale')) ''
Add-Item '静态' '布局尺寸/坐标统一经过 DPI 缩放辅助函数' ($src.Contains('function New-DpiPoint') -and $src.Contains('function New-DpiSize') -and $src.Contains('function New-DpiPadding') -and $src.Contains('New-DpiPoint $x $y') -and $src.Contains('New-DpiSize $w $h')) ''
Add-Item '静态' '含底部素材声明入口并加载壁纸库版权声明文档' ($src.Contains("`$lblNotice.Text = '素材声明'") -and $src.Contains('壁纸库版权声明.md') -and $src.Contains('notepad.exe')) ''
Add-Item '静态' '仓库包含壁纸库版权声明文档' (Test-Path -LiteralPath (Join-Path $Root '壁纸库版权声明.md')) ''

# v3.2.0：最小权限按需提权 + PerMonitorV2 跨屏 DPI + 设置记忆 + 一键导入 + 双击启动 / 诊断
Add-Item '静态' 'PerMonitorV2 感知 + 跨显示器 DPI 自动重建（含防循环）' ($src.Contains('SetProcessDpiAwarenessContext') -and $src.Contains('GetDpiForMonitor') -and $src.Contains('function Restart-GalleryUiForDpi') -and $src.Contains('DpiWatchTimer') -and $src.Contains('dpiRestartAt')) ''
Add-Item '静态' '设置持久化 settings.json 并恢复窗口/模式/筛选/自定义壁纸库' ($src.Contains('settings.json') -and $src.Contains('function Read-SettingsFile') -and $src.Contains('function Write-SettingsFile') -and $src.Contains('function Save-AppSettings') -and $src.Contains('$script:Config.wallpaperLib') -and $src.Contains('$script:Config.lastWallSet')) ''
Add-Item '静态' '应用内壁纸库导入支持 ZIP/文件夹/清单 JSON 且防 Zip Slip' ($src.Contains('function Expand-WallpaperArchive') -and $src.Contains('function Import-WallpaperInput') -and $src.Contains('function Get-WallpaperManifestRoot') -and $src.Contains('压缩包包含非法路径') -and $src.Contains('function Invoke-ImportZipDialog') -and $src.Contains('function Invoke-ImportFolderDialog') -and $src.Contains('-ImportWallpaper')) ''
Add-Item '静态' '提权辅助进程通过 helper_result.json 回传结果并校验引号/换行' ($src.Contains('helper_result.json') -and $src.Contains('function Write-HelperResult') -and $src.Contains('参数 -SetLock 包含非法字符') -and $src.Contains('参数 -ImportWallpaper 包含非法字符')) ''
Add-Item '静态' '底部增加使用帮助/导入壁纸库入口并含 Get-HelpText' ($src.Contains("`$lblHelp.Text = '使用帮助'") -and $src.Contains("`$lblImport.Text = '导入壁纸库'") -and $src.Contains('function Get-HelpText') -and $src.Contains('Ctrl+F')) ''
Add-Item '静态' '提供 -Doctor 环境诊断并输出版本/壁纸库状态/来源' ($src.Contains('if ($Doctor)') -and $src.Contains('壁纸库状态：') -and $src.Contains('壁纸库来源：') -and $src.Contains("`$script:AppVersion = '3.3.2'")) ''
Add-Item '静态' '完整发行包内置壁纸库解析与来源标记（程序目录\田曦薇壁纸库）' ($src.Contains('function Get-BundledWallpaperLibDir') -and $src.Contains('function Test-WallpaperLibIsBundled') -and $src.Contains('$bundled = Get-BundledWallpaperLibDir') -and $src.Contains('if (Test-WallpaperLibRoot $bundled) { return $bundled }') -and $src.Contains('程序内置（完整版）')) ''
# v3.3.1：主题文件体检与修复（被美化软件写成非标准 .A/.W 段时备份并修复）
Add-Item '静态' '含 Custom.theme 非标准 .A/.W 段检测/备份/修复函数与 -RepairTheme 参数' ($src.Contains('function Test-CustomThemeHealth') -and $src.Contains('function Repair-CustomThemeFile') -and $src.Contains('function Get-SanitizedThemeText') -and $src.Contains('[switch]$RepairTheme') -and $src.Contains('(?:A|W)')) ''
Add-Item '静态' '应用图标与 GUI 启动时自动体检主题文件（测试/只读模式跳过）' ($src.Contains('Repair-CustomThemeFile -Quiet') -and $src.Contains('if ($th0.Exists -and -not $th0.Healthy)') -and $src.Contains('if (-not $env:TXW_TEST_OUT)') -and $src.Contains('参数 -RepairTheme 不能与其他操作同时使用')) ''
Add-Item '静态' '-Doctor 输出主题文件体检结果且 -RepairTheme 不读写用户设置' ($src.Contains('$themeHealth.Message') -and $src.Contains('-and -not $RepairTheme -and -not $env:TXW_TEST_OUT')) ''
$cmdPath = Join-Path $Root 'Start-Gallery.cmd'
$cmdSrc = ''
if (Test-Path -LiteralPath $cmdPath) { $cmdSrc = [System.IO.File]::ReadAllText($cmdPath) }
Add-Item '静态' '提供 ASCII 双击启动脚本 Start-Gallery.cmd' ((Test-Path -LiteralPath $cmdPath) -and $cmdSrc.Contains('*_v2.ps1') -and $cmdSrc.Contains('powershell.exe') -and $cmdSrc.Contains('-STA') -and (-not ($cmdSrc -match '[^\x00-\x7F]'))) ''
# v3.3.2：启动失败修复（全局 LIB/INCLUDE 残留无效 SDK 路径导致 Add-Type 编译致命中断）
Add-Item '静态' '入口清空 LIB/INCLUDE 隔离 C# 编译环境' ($src.Contains('$env:LIB = ''') -and $src.Contains('$env:INCLUDE = ''')) ''
Add-Item '静态' 'Add-Type 使用 -IgnoreWarnings 抵御无效搜索路径告警' ($src.Contains('Add-Type -IgnoreWarnings -TypeDefinition')) ''
Add-Item '静态' '启动器重定向日志到 launcher.log 并在失败时提示' ($cmdSrc.Contains('launcher.log') -and $cmdSrc.Contains('2>&1') -and $cmdSrc.Contains('errorlevel 1') -and $cmdSrc.Contains('pause')) ''
Add-Item '静态' '测试模式/快照/CLI 不读写真实用户设置' ($src.Contains('$script:SettingsAllowed =') -and $src.Contains('TXW_TEST_OUT') -and $src.Contains('if (-not $script:SettingsAllowed) { return }')) ''

# ============ 2. -List 命令行 ============
try {
    $listOut = & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $Main -List
    $listCode = $LASTEXITCODE
    $listArr = @($listOut)
    Add-Item '命令行' '-List 正常列出 77 套风格' ($listCode -eq 0 -and $listArr.Count -ge 77 -and ([string]$listArr[0]) -match '77') ("exit=$listCode lines=$($listArr.Count)")
}
catch { Add-Item '命令行' '-List 正常列出 77 套风格' $false $_.Exception.Message }

# 第三轮：缺失壁纸库 + -WallpaperDir 覆盖时 -Snapshot 应正常输出（同时验证 -Snapshot 只读不提权路径）
$missPng = Join-Path $env:TEMP ('txw_test_missinglib_' + $PID + '.png')
$missDir = Join-Path $env:TEMP ('txw_test_no_gallery_' + $PID)
try {
    Remove-Item -LiteralPath $missPng -Force -ErrorAction SilentlyContinue
    $missArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', $Main, '-Snapshot', $missPng, '-SnapMode', 'wall', '-WallpaperDir', $missDir)
    $missOut = & powershell.exe @missArgs 2>&1
    $missCode = $LASTEXITCODE
    $missSize = 0
    if (Test-Path -LiteralPath $missPng) { $missSize = (Get-Item -LiteralPath $missPng).Length }
    Add-Item '命令行' '缺失壁纸库 + -WallpaperDir 覆盖时 -Snapshot 正常输出' ($missCode -eq 0 -and $missSize -gt 10000) ("exit=$missCode size=$missSize")
}
catch { Add-Item '命令行' '缺失壁纸库 + -WallpaperDir 覆盖时 -Snapshot 正常输出' $false $_.Exception.Message }
finally {
    foreach ($f in @($missPng, ($missPng + '.err.txt'))) {
        try { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } } catch { }
    }
}

# 第三轮：非法参数应在提权/启动 GUI 前被拒绝（非法的 -SnapFilter；-Apply 引号校验见静态断言）
try {
    $psiBad = New-Object System.Diagnostics.ProcessStartInfo
    $psiBad.FileName = 'powershell.exe'
    $psiBad.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + $Main + '" -SnapFilter INVALID'
    $psiBad.UseShellExecute = $false
    $psiBad.RedirectStandardOutput = $true
    $psiBad.RedirectStandardError = $true
    $procBad = [System.Diagnostics.Process]::Start($psiBad)
    $badOutText = $procBad.StandardOutput.ReadToEnd()
    $badErrText = $procBad.StandardError.ReadToEnd()
    $procBad.WaitForExit()
    $badCode = $procBad.ExitCode
    $badText = $badOutText + "`n" + $badErrText
    Add-Item '命令行' '非法 -SnapFilter 参数被拒绝且不启动 GUI' ($badCode -ne 0 -and $badText -match '-SnapFilter') ("exit=$badCode")
}
catch { Add-Item '命令行' '非法 -SnapFilter 参数被拒绝且不启动 GUI' $false $_.Exception.Message }

# v3.2.0 命令行：-Doctor 诊断（v3.3.0 增加壁纸库来源）
try {
    $docOut = & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $Main -Doctor
    $docCode = $LASTEXITCODE
    $docText = @($docOut) -join "`n"
    Add-Item '命令行' '-Doctor 输出环境诊断并以 0 退出' ($docCode -eq 0 -and $docText -match '田曦薇 · 风格馆 v3\.3\.2' -and $docText -match '壁纸库状态' -and $docText -match '壁纸库来源' -and $docText -match '主题文件：' -and $docText -match '设置文件') ("exit=$docCode")
}
catch { Add-Item '命令行' '-Doctor 输出环境诊断并以 0 退出' $false $_.Exception.Message }

# v3.3.0 命令行：程序目录带内置壁纸库时 -Doctor 自动识别且无需导入
$bunBase = [System.IO.Path]::GetFullPath((Join-Path $env:TEMP ('txw_test_bundled_app_' + $PID)))
try {
    $bunLib = Join-Path $bunBase '田曦薇壁纸库'
    $bunMeta = Join-Path $bunLib '00_总览'
    [void](New-Item -ItemType Directory -Path $bunMeta -Force)
    Copy-Item -LiteralPath $Main -Destination (Join-Path $bunBase '图标风格切换器_v2.ps1') -Force
    Copy-Item -LiteralPath (Join-Path $Root 'themes_v2.json') -Destination (Join-Path $bunBase 'themes_v2.json') -Force
    $miniManifest = '[{"id":"D001","cat":"D","cat_name":"横屏电脑壁纸","title":"测试壁纸","origin":"test","count":1,"max_w":1920,"max_h":1080,"dir":"横屏电脑壁纸/D001","cover_file":"01.jpg","files":["01.jpg"]}]'
    [System.IO.File]::WriteAllText((Join-Path $bunMeta '壁纸库清单.json'), $miniManifest, (New-Object System.Text.UTF8Encoding($false)))
    $bunAppData = Join-Path $bunBase 'appdata'
    $psiBun = New-Object System.Diagnostics.ProcessStartInfo
    $psiBun.FileName = 'powershell.exe'
    $psiBun.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + (Join-Path $bunBase '图标风格切换器_v2.ps1') + '" -Doctor'
    $psiBun.UseShellExecute = $false
    $psiBun.RedirectStandardOutput = $true
    $psiBun.RedirectStandardError = $true
    $psiBun.EnvironmentVariables['LOCALAPPDATA'] = $bunAppData
    try { [void]$psiBun.EnvironmentVariables.Remove('TXW_WALLPAPER_LIB') } catch { }
    $procBun = [System.Diagnostics.Process]::Start($psiBun)
    $bunOut = $procBun.StandardOutput.ReadToEnd()
    $bunErr = $procBun.StandardError.ReadToEnd()
    $procBun.WaitForExit()
    $bunCode = $procBun.ExitCode
    $bunWant = [System.IO.Path]::GetFullPath($bunLib)
    $bunOk = ($bunCode -eq 0 -and $bunOut.Contains('壁纸库路径：' + $bunWant) -and $bunOut.Contains('壁纸库来源：程序内置（完整版）') -and $bunOut.Contains('1 套 / 1 张'))
    Add-Item '命令行' '-Doctor 自动识别程序目录内置壁纸库（下载解压即用）' $bunOk ("exit=$bunCode out=$($bunOut -replace '\r?\n',' | ') err=$($bunErr.Trim())")
}
catch { Add-Item '命令行' '-Doctor 自动识别程序目录内置壁纸库（下载解压即用）' $false $_.Exception.Message }
finally {
    try { if ((Test-Path -LiteralPath $bunBase) -and ([System.IO.Path]::GetFileName($bunBase) -like 'txw_test_bundled_app_*')) { Remove-Item -LiteralPath $bunBase -Recurse -Force } } catch { }
}

# v3.2.0 命令行：-ImportWallpaper 指向本地壁纸库文件夹，在隔离的 LocalAppData 中写入 settings.json
$impBase = Join-Path $env:TEMP ('txw_test_cli_import_' + $PID)
try {
    $impLib = Join-Path $impBase 'lib\00_总览'
    [void](New-Item -ItemType Directory -Path $impLib -Force)
    [System.IO.File]::WriteAllText((Join-Path $impLib '壁纸库清单.json'), '[]', (New-Object System.Text.UTF8Encoding($false)))
    $impAppData = Join-Path $impBase 'appdata'
    $psiImp = New-Object System.Diagnostics.ProcessStartInfo
    $psiImp.FileName = 'powershell.exe'
    $psiImp.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + $Main + '" -ImportWallpaper "' + (Join-Path $impBase 'lib') + '"'
    $psiImp.UseShellExecute = $false
    $psiImp.RedirectStandardOutput = $true
    $psiImp.RedirectStandardError = $true
    $psiImp.EnvironmentVariables['LOCALAPPDATA'] = $impAppData
    $procImp = [System.Diagnostics.Process]::Start($psiImp)
    $impOutText = $procImp.StandardOutput.ReadToEnd()
    $impErrText = $procImp.StandardError.ReadToEnd()
    $procImp.WaitForExit()
    $impCode = $procImp.ExitCode
    $impSettings = Join-Path $impAppData 'TianXiweiStyleGallery\settings.json'
    $impSaved = $false
    if (Test-Path -LiteralPath $impSettings) {
        $impObj = Get-Content -LiteralPath $impSettings -Raw -Encoding UTF8 | ConvertFrom-Json
        $impSaved = ([string]$impObj.wallpaperLib -eq [System.IO.Path]::GetFullPath((Join-Path $impBase 'lib')))
    }
    Add-Item '命令行' '-ImportWallpaper 保存自定义壁纸库到隔离 settings.json' ($impCode -eq 0 -and $impSaved) ("exit=$impCode saved=$impSaved out=$($impOutText.Trim()) err=$($impErrText.Trim())")
}
catch { Add-Item '命令行' '-ImportWallpaper 保存自定义壁纸库到隔离 settings.json' $false $_.Exception.Message }
finally {
    try { if ((Test-Path -LiteralPath $impBase) -and ([System.IO.Path]::GetFileName($impBase) -like 'txw_test_cli_import_*')) { Remove-Item -LiteralPath $impBase -Recurse -Force } } catch { }
}

# v3.3.1 命令行：-RepairTheme 修复被美化软件写坏的主题文件（非标准 .A/.W 段 + 类 UTF-7 乱码值），保留原编码并备份
$repBase = Join-Path $env:TEMP ('txw_test_theme_' + $PID)
try {
    [void](New-Item -ItemType Directory -Path $repBase -Force)
    $repFile = Join-Path $repBase 'Custom.theme'
    $corrupt = @(
        '; Copyright (c) Microsoft Corp.',
        '',
        '[Theme]',
        'DisplayName=未保存的主题',
        '[Control Panel\Desktop]',
        'Wallpaper=%USERPROFILE%\Pictures\田曦薇壁纸库\横屏电脑壁纸\D010_微博横屏·4K8K精选\07.jpg',
        '[CLSID\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon]',
        'Full=%USERPROFILE%\Pictures\IconStyles\packs\T041_梦幻_微博之夜黑纱\recycle-full.ico,0',
        '[Theme.A]',
        'DisplayName=未保存的主题',
        '[Theme.W]',
        'DisplayName=+ZypP3VtYdoROO5iY-',
        '[Control Panel\Desktop.W]',
        'Wallpaper=+ACU-USERPROFILE+ACUAXA-Pictures+AFx1MGbmhYdYwX64XpMAXGoqXE91NYERWMF+uABc-D010-07.jpg',
        '[CLSID\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon.W]',
        'full=+ACU-USERPROFILE+ACUAXA-Pictures+AFw-IconStyles+AFw-packs+AFw-T041-recycle-full.ico,0'
    ) -join "`r`n"
    $encAnsi = [System.Text.Encoding]::Default
    [System.IO.File]::WriteAllBytes($repFile, $encAnsi.GetBytes($corrupt + "`r`n"))
    $psiRep = New-Object System.Diagnostics.ProcessStartInfo
    $psiRep.FileName = 'powershell.exe'
    $psiRep.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + $Main + '" -RepairTheme'
    $psiRep.UseShellExecute = $false
    $psiRep.RedirectStandardOutput = $true
    $psiRep.RedirectStandardError = $true
    $psiRep.EnvironmentVariables['TXW_THEME_FILE'] = $repFile
    $procRep = [System.Diagnostics.Process]::Start($psiRep)
    $repOut = $procRep.StandardOutput.ReadToEnd()
    $repErr = $procRep.StandardError.ReadToEnd()
    $procRep.WaitForExit()
    $repCode = $procRep.ExitCode
    $repNew = $encAnsi.GetString([System.IO.File]::ReadAllBytes($repFile))
    $repBaks = @(Get-ChildItem -LiteralPath $repBase -Filter 'Custom.theme.bak-*' -ErrorAction SilentlyContinue)
    $repOk = ($repCode -eq 0 -and $repNew.Contains('[Theme]') -and $repNew.Contains('[Control Panel\Desktop]') -and (-not $repNew.Contains('.W]')) -and (-not $repNew.Contains('.A]')) -and (-not $repNew.Contains('+ACU-')) -and (-not $repNew.Contains('+Zyp')) -and $repNew.Contains('田曦薇壁纸库') -and $repNew.Contains('recycle-full.ico,0') -and $repBaks.Count -eq 1 -and $repBaks[0].Length -gt 0)
    Add-Item '命令行' '-RepairTheme 移除非标准 .A/.W 段与乱码值并备份原文件' $repOk ("exit=$repCode bak=$($repBaks.Count) err=$($repErr.Trim())")
    # 幂等：第二次运行应提示无需修复且不再新增备份
    $psiRep2 = New-Object System.Diagnostics.ProcessStartInfo
    $psiRep2.FileName = 'powershell.exe'
    $psiRep2.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + $Main + '" -RepairTheme'
    $psiRep2.UseShellExecute = $false
    $psiRep2.RedirectStandardOutput = $true
    $psiRep2.RedirectStandardError = $true
    $psiRep2.EnvironmentVariables['TXW_THEME_FILE'] = $repFile
    $procRep2 = [System.Diagnostics.Process]::Start($psiRep2)
    $repOut2 = $procRep2.StandardOutput.ReadToEnd()
    $procRep2.WaitForExit()
    $repBaks2 = @(Get-ChildItem -LiteralPath $repBase -Filter 'Custom.theme.bak-*' -ErrorAction SilentlyContinue)
    Add-Item '命令行' '-RepairTheme 对正常主题幂等（无需修复、不新增备份）' ($procRep2.ExitCode -eq 0 -and $repOut2.Contains('无需修复') -and $repBaks2.Count -eq 1) ("exit=$($procRep2.ExitCode) bak=$($repBaks2.Count)")
    # 非法组合：-RepairTheme 与 -Doctor 不能同时使用
    $psiRep3 = New-Object System.Diagnostics.ProcessStartInfo
    $psiRep3.FileName = 'powershell.exe'
    $psiRep3.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + $Main + '" -RepairTheme -Doctor'
    $psiRep3.UseShellExecute = $false
    $psiRep3.RedirectStandardOutput = $true
    $psiRep3.RedirectStandardError = $true
    $psiRep3.EnvironmentVariables['TXW_THEME_FILE'] = $repFile
    $procRep3 = [System.Diagnostics.Process]::Start($psiRep3)
    $repErr3 = $procRep3.StandardError.ReadToEnd()
    $procRep3.WaitForExit()
    Add-Item '命令行' '-RepairTheme 与 -Doctor 组合被拒绝' ($procRep3.ExitCode -ne 0 -and $repErr3 -match '-RepairTheme') ("exit=$($procRep3.ExitCode)")
}
catch { Add-Item '命令行' '-RepairTheme 移除非标准 .A/.W 段与乱码值并备份原文件' $false $_.Exception.Message }
finally {
    try { if ((Test-Path -LiteralPath $repBase) -and ([System.IO.Path]::GetFileName($repBase) -like 'txw_test_theme_*')) { Remove-Item -LiteralPath $repBase -Recurse -Force } } catch { }
}

# v3.2.0 命令行：非法参数组合被拒绝且不启动 GUI / 不弹 UAC
try {
    $psiBad2 = New-Object System.Diagnostics.ProcessStartInfo
    $psiBad2.FileName = 'powershell.exe'
    $psiBad2.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + $Main + '" -RegistryOnly'
    $psiBad2.UseShellExecute = $false
    $psiBad2.RedirectStandardOutput = $true
    $psiBad2.RedirectStandardError = $true
    $procBad2 = [System.Diagnostics.Process]::Start($psiBad2)
    $bad2Out = $procBad2.StandardOutput.ReadToEnd()
    $bad2Err = $procBad2.StandardError.ReadToEnd()
    $procBad2.WaitForExit()
    $bad2Code = $procBad2.ExitCode
    $bad2Text = $bad2Out + "`n" + $bad2Err
    Add-Item '命令行' '非法参数 -RegistryOnly 未搭配 -Apply 被拒绝' ($bad2Code -ne 0 -and $bad2Text -match '-RegistryOnly') ("exit=$bad2Code")
}
catch { Add-Item '命令行' '非法参数 -RegistryOnly 未搭配 -Apply 被拒绝' $false $_.Exception.Message }

# ============ 3. 运行时功能测试（注入钩子到临时副本） ============
$anchor = '[void]$form.ShowDialog()'
if (-not $src.Contains($anchor)) { Add-Item '运行时' '找到注入锚点' $false '' }
else {
    Add-Item '运行时' '找到注入锚点' $true ''
    $hook = @'

# ======================= TXW 自动化测试钩子（仅注入临时副本） =======================
$form.Add_Shown({
    $testOut = $env:TXW_TEST_OUT
    if (-not $testOut) { return }
    $script:__tRes = New-Object System.Collections.ArrayList
    function __T([string]$name, [bool]$ok, [string]$detail = '') {
        [void]$script:__tRes.Add([pscustomobject]@{ Name = $name; Pass = [bool]$ok; Detail = [string]$detail })
    }
    function __Shot([string]$file) {
        try {
            # 空状态卡片是窗体顶层叠加层，DrawToBitmap 抓不到 Z 序，只能截真实屏幕；
            # 非 DPI 感知进程在 150% 缩放下坐标会错位，先把窗体临时移到 (0,0) 再截客户区，截完还原。
            $oldLoc = $form.Location
            $oldTop = $form.TopMost
            $form.Location = New-Object System.Drawing.Point(0, 0)
            $form.TopMost = $true
            $form.Activate()
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 260
            $r = $form.RectangleToScreen($form.ClientRectangle)
            # 非 DPI 感知进程里坐标被系统虚拟化，而 CopyFromScreen 读的是物理像素：按系统 DPI 缩放换算成物理矩形
            $scale = 1.0
            try {
                # 非 DPI 感知进程里 Screen 返回逻辑分辨率（2560×1440），而 CopyFromScreen 读物理像素（3840×2160）
                $vw = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
                $vc = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.CurrentHorizontalResolution -gt 0 } | Sort-Object CurrentHorizontalResolution -Descending | Select-Object -First 1
                if ($vc -and $vw -gt 0) {
                    $s = [double]$vc.CurrentHorizontalResolution / [double]$vw
                    if ($s -gt 1.0 -and $s -lt 4.0) { $scale = $s }
                }
            }
            catch { }
            $bw = [int]($form.ClientSize.Width * $scale); $bh = [int]($form.ClientSize.Height * $scale)
            $px = [int]($r.X * $scale); $py = [int]($r.Y * $scale)
            $bmp = New-Object System.Drawing.Bitmap($bw, $bh)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.CopyFromScreen((New-Object System.Drawing.Point($px, $py)), [System.Drawing.Point]::Empty, (New-Object System.Drawing.Size($bw, $bh)))
            $g.Dispose()
            $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
            $bmp.Dispose()
            $form.TopMost = $oldTop
            $form.Location = $oldLoc
            return $true
        }
        catch { return $false }
    }
    try {
        # ---- 3.1 空闲预热 + 启动状态 ----
        $wt = [System.Diagnostics.Stopwatch]::StartNew()
        while (-not $script:WallBuilt -and $wt.ElapsedMilliseconds -lt 6000) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 15
        }
        __T '空闲分片预热在 6s 内建完 135 张壁纸卡片' ([bool]$script:WallBuilt -and $script:WallCards.Count -eq 135 -and $script:WallSets.Count -eq 135) ("built=$($script:WallBuilt) cards=$($script:WallCards.Count) ms=$($wt.ElapsedMilliseconds)")
        __T '启动后处于图标模式' ($script:Mode -eq 'icons' -and $content.Visible -and -not $wallPanel.Visible) "mode=$($script:Mode)"
        __T '窗口标题 田曦薇 · 风格馆' ($form.Text -eq '田曦薇 · 风格馆') $form.Text
        __T '窗口客户区按 DPI 缩放为设计尺寸 1260×840' ($form.ClientSize.Width -eq (Get-DpiPx 1260) -and $form.ClientSize.Height -eq (Get-DpiPx 840)) "$($form.ClientSize.Width)x$($form.ClientSize.Height) scale=$($script:DpiScale)"
        __T '已声明 DPI 感知且缩放系数在 1.0~4.0 合法区间' ($script:DpiScale -ge 1.0 -and $script:DpiScale -le 4.0) "dpiScale=$($script:DpiScale)"
        __T 'DPI 感知为 PerMonitorV2 或兼容回退且启动 DPI 合法' (($script:DpiApi -eq 'permonitorv2' -or $script:DpiApi -eq 'system') -and $script:StartupDpi -ge 96 -and $script:StartupDpiScale -ge 1.0) "api=$($script:DpiApi) dpi=$($script:StartupDpi) scale=$($script:StartupDpiScale)"
        __T '窗口未超出当前屏幕工作区' ($form.Width -le [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Width -and $form.Height -le [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Height) "form=$($form.Width)x$($form.Height)"
        __T '模式分段按钮文案为 图标 / 壁纸' ($btnModeIcons.Text -eq '图标' -and $btnModeWall.Text -eq '壁纸') "$($btnModeIcons.Text)/$($btnModeWall.Text)"
        __T '搜索占位文案为 搜索图标 / 壁纸…' ($script:PhText -eq '搜索图标 / 壁纸…') $script:PhText
        __T '右上角三按钮文案为 随机 / 壁纸库 / 图标包' ($btnRandom.Text -eq '随机' -and $btnWallDir.Text -eq '壁纸库' -and $btnPacks.Text -eq '图标包') "$($btnRandom.Text)/$($btnWallDir.Text)/$($btnPacks.Text)"
        __T '右上角三按钮逻辑尺寸一致 64×32' ($btnRandom.Width -eq (Get-DpiPx 64) -and $btnRandom.Height -eq (Get-DpiPx 32) -and $btnWallDir.Size -eq $btnRandom.Size -and $btnPacks.Size -eq $btnRandom.Size) "$($btnRandom.Size) $($btnWallDir.Size) $($btnPacks.Size)"
        __T '右上角三按钮逻辑间距 8px 等距' ((($btnWallDir.Left - $btnRandom.Right) -eq (Get-DpiPx 8)) -and (($btnPacks.Left - $btnWallDir.Right) -eq (Get-DpiPx 8))) "$($btnWallDir.Left)-$($btnRandom.Right) / $($btnPacks.Left)-$($btnWallDir.Right)"
        __T '底部素材声明入口可点击且与计数不重叠' ($lblNotice.Visible -and $lblNotice.Text -eq '素材声明' -and $lblCount.Left -ge $lblNotice.Right) "notice=$($lblNotice.Left)..$($lblNotice.Right) count=$($lblCount.Left)..$($lblCount.Right)"
        __T '底栏 使用帮助 / 导入壁纸库 / 素材声明 / 计数 依次排列且不重叠' ($lblHelp.Visible -and $lblHelp.Text -eq '使用帮助' -and $lblImport.Visible -and $lblImport.Text -eq '导入壁纸库' -and $lblNotice.Text -eq '素材声明' -and $status.Right -le $lblHelp.Left -and $lblHelp.Right -le $lblImport.Left -and $lblImport.Right -le $lblNotice.Left -and $lblNotice.Right -le $lblCount.Left) "status..$($status.Right) help=$($lblHelp.Left)..$($lblHelp.Right) import=$($lblImport.Left)..$($lblImport.Right) notice=$($lblNotice.Left)..$($lblNotice.Right) count=$($lblCount.Left)"
        $helpText = Get-HelpText
        __T '使用帮助包含快捷键、内置壁纸库与下载说明' ($helpText -match 'Ctrl\+F' -and $helpText -match '导入壁纸库' -and $helpText -match '内置' -and $helpText -match 'releases/latest' -and $helpText -match '普通权限') ''
        __T '测试模式禁用真实用户设置读写' (-not $script:SettingsAllowed) "allowed=$($script:SettingsAllowed)"
        $stack = New-Object System.Collections.Stack
        $stack.Push($form)
        $dupCnt = 0
        while ($stack.Count -gt 0) {
            $c = $stack.Pop()
            if ($c -is [System.Windows.Forms.Label] -and $c.Visible -and ([string]$c.Text -match '田曦薇')) { $dupCnt++ }
            foreach ($ch in $c.Controls) { $stack.Push($ch) }
        }
        __T '页内没有重复的「田曦薇」大标题' ($dupCnt -eq 0) "visibleLabels=$dupCnt"
        $expectLib = Join-Path ([Environment]::GetFolderPath('MyPictures')) '田曦薇壁纸库'
        __T '壁纸库默认解析到 图片\田曦薇壁纸库（已知文件夹）' ($WallpaperLib -eq $expectLib) $WallpaperLib
        # v3.3.0：程序目录存在内置壁纸库时优先于外部已知文件夹解析，实现下载解压即用
        $bunTmpRoot = [System.IO.Path]::GetFullPath((Join-Path $env:TEMP ('txw_test_bundled_resolve_' + $PID)))
        $bunResolveOk = $false; $bunResolveDetail = ''
        $oldRootForBundle = $Root
        try {
            $bm = Join-Path $bunTmpRoot '田曦薇壁纸库\00_总览'
            [void](New-Item -ItemType Directory -Path $bm -Force)
            [System.IO.File]::WriteAllText((Join-Path $bm '壁纸库清单.json'), '[]', (New-Object System.Text.UTF8Encoding($false)))
            $script:Root = $bunTmpRoot
            $gotBun = Resolve-WallpaperLib ''
            $wantBun = [System.IO.Path]::GetFullPath((Join-Path $bunTmpRoot '田曦薇壁纸库'))
            $bunResolveOk = ($gotBun -eq $wantBun -and (Test-WallpaperLibRoot $gotBun) -and (Test-WallpaperLibIsBundled $gotBun))
            $bunResolveDetail = "got=$gotBun bundled=$(Test-WallpaperLibIsBundled $gotBun)"
        }
        catch { $bunResolveDetail = $_.Exception.Message }
        finally {
            $script:Root = $oldRootForBundle
            try { if ((Test-Path -LiteralPath $bunTmpRoot) -and ([System.IO.Path]::GetFileName($bunTmpRoot) -like 'txw_test_bundled_resolve_*')) { Remove-Item -LiteralPath $bunTmpRoot -Recurse -Force } } catch { }
        }
        __T '程序目录内置壁纸库优先于「图片」已知文件夹解析' $bunResolveOk $bunResolveDetail
        $expectData = Join-Path $env:LOCALAPPDATA 'TianXiweiStyleGallery'
        __T '状态与日志文件位于 LocalAppData\TianXiweiStyleGallery' ($script:WallStateFile -eq (Join-Path $expectData 'wall_state.json') -and $script:LogFile -eq (Join-Path $expectData 'app.log')) "$($script:WallStateFile) | $($script:LogFile)"

        # ---- 3.2 图标卡片 / 筛选 / 搜索 / 空状态 ----
        __T '图标卡片 78 张（77 套 + Windows 默认）' ($script:CardPanels.Count -eq 78) "count=$($script:CardPanels.Count)"
        __T '图标计数文案 显示 78 / 78 套' ($lblCount.Text -eq '显示 78 / 78 套') $lblCount.Text
        __T '图标分类标签 12 个' ($script:TabButtons.Count -eq 12) "count=$($script:TabButtons.Count)"
        $tabOk = (@($script:TabButtons | Where-Object { $_.Text -eq '古风 5' }).Count -eq 1) -and (@($script:TabButtons | Where-Object { $_.Text -eq 'Windows 默认' }).Count -eq 1)
        __T '图标分类标签含 古风 5 / Windows 默认' $tabOk (($script:TabButtons | ForEach-Object { $_.Text }) -join '|')
        $script:Filter = '01'; Update-Filter
        $vis = @($script:CardPanels | Where-Object { $_.Panel.Visible }).Count
        __T '图标筛选 古风(01) → 5 套' ($vis -eq 5 -and $lblCount.Text -eq '显示 5 / 78 套') "vis=$vis $($lblCount.Text)"
        $script:Filter = 'default'; Update-Filter
        $vis = @($script:CardPanels | Where-Object { $_.Panel.Visible }).Count
        __T '图标筛选 Windows 默认 → 1 套' ($vis -eq 1) "vis=$vis"
        $script:Filter = 'all'; Update-Filter
        $script:PhActive = $false
        $txtSearch.Text = '古风'; Update-Filter
        $vis = @($script:CardPanels | Where-Object { $_.Panel.Visible }).Count
        $expectHit = @($script:CardPanels | Where-Object { $_.Hay.Contains('古风') }).Count
        __T '图标搜索 古风 → 与 Hay 命中数一致（含扩展名/分类关键词）' ($expectHit -ge 5 -and $vis -eq $expectHit -and $lblCount.Text -eq ('显示 ' + $expectHit + ' / 78 套')) "vis=$vis expect=$expectHit $($lblCount.Text)"
        $txtSearch.Text = 'zzzzzz'; Update-Filter
        __T '图标无结果 → 计数 0' ($lblCount.Text -eq '显示 0 / 78 套') $lblCount.Text
        __T '图标无结果 → 空状态卡片显示且文案正确' ($emptyPanel.Visible -and $lblEmptyTitle.Text -eq '没有找到匹配的图标' -and $lblEmptyHint.Text -match '清空搜索') "visible=$($emptyPanel.Visible) title=$($lblEmptyTitle.Text)"
        $shot1 = __Shot (Join-Path $env:TXW_TEST_SHOT '空状态_图标.png')
        $txtSearch.Text = ''; Update-Filter
        __T '图标清空搜索 → 恢复 78 套且空状态隐藏' ($lblCount.Text -eq '显示 78 / 78 套' -and -not $emptyPanel.Visible) "$($lblCount.Text) emptyVis=$($emptyPanel.Visible)"
        Show-EmptyState '未找到壁纸库' '可直接导入下载的分享包 ZIP，或选择已解压的壁纸库文件夹' -LibraryActions
        $expectRoundKey = ('{0}x{1}r{2}' -f $emptyPanel.Width, $emptyPanel.Height, (Get-DpiPx 20))
        $libGuideOk = $btnEmptyImportZip.Visible -and $btnEmptyPickFolder.Visible -and ($emptyPanel.Height -eq (Get-DpiPx 160)) -and ([string]$emptyPanel.RoundKey -eq $expectRoundKey)
        $libGuideDetail = "zipBtn=$($btnEmptyImportZip.Visible) folderBtn=$($btnEmptyPickFolder.Visible) h=$($emptyPanel.Height) round=$($emptyPanel.RoundKey)"
        Show-EmptyState '没有找到匹配的图标' '换个关键词试试，或点搜索框右侧的 × 清空搜索'
        $libGuideRestore = (-not $btnEmptyImportZip.Visible) -and (-not $btnEmptyPickFolder.Visible) -and ($emptyPanel.Height -eq (Get-DpiPx 112))
        Update-Filter
        __T '壁纸库缺失空状态提供导入 ZIP / 选择文件夹按钮且普通空状态不显示' ($libGuideOk -and $libGuideRestore -and (-not $emptyPanel.Visible)) $libGuideDetail
        # Esc：搜索框有内容时先清空搜索，不关闭窗口
        $escOk = $false; $escDetail = ''
        try {
            $form.Activate()
            $txtSearch.Focus()
            [System.Windows.Forms.Application]::DoEvents()
            $script:PhActive = $false
            $txtSearch.Text = 'zzzzzz'; Update-Filter
            $focusedBefore = $txtSearch.Focused
            if (-not ('TxwKeyHelper' -as [type])) {
                Add-Type -TypeDefinition 'using System.Reflection; using System.Windows.Forms; public static class TxwKeyHelper { public static void RaiseKeyDown(Form f, Keys key) { var m = typeof(Form).GetMethod("OnKeyDown", BindingFlags.Instance | BindingFlags.NonPublic); m.Invoke(f, new object[] { new KeyEventArgs(key) }); } }' -ReferencedAssemblies 'System.Windows.Forms'
            }
            [TxwKeyHelper]::RaiseKeyDown($form, [System.Windows.Forms.Keys]::Escape)
            [System.Windows.Forms.Application]::DoEvents()
            $escOk = ($focusedBefore -and (-not $form.IsDisposed) -and $txtSearch.Text -eq '' -and $lblCount.Text -eq '显示 78 / 78 套')
            $escDetail = "focus=$focusedBefore text='$($txtSearch.Text)' count=$($lblCount.Text)"
        }
        catch { $escDetail = $_.Exception.Message }
        if (-not $form.IsDisposed) { $script:PhActive = $false; $txtSearch.Text = ''; Update-Filter }
        __T '搜索框有内容时 Esc 先清空搜索且不关闭窗口' $escOk $escDetail

        # ---- 3.3 切到壁纸模式 ----
        Set-Mode 'wall'
        [System.Windows.Forms.Application]::DoEvents()
        __T '切换壁纸模式成功' ($script:Mode -eq 'wall' -and $wallPanel.Visible -and -not $content.Visible) "mode=$($script:Mode)"
        __T '默认壁纸筛选为 ALL（全部）' ($script:WallFilter -eq 'ALL') $script:WallFilter
        $wtab = ($script:WallTabButtons | ForEach-Object { $_.Text }) -join '|'
        __T '壁纸分类标签：全部135/横屏电脑10/竖屏手机18/全部高清28/旧版精选107' ($wtab -eq '全部 135|横屏电脑 10|竖屏手机 18|全部高清 28|旧版精选 107') $wtab
        __T '壁纸默认计数 显示 135 / 135 套 · 1349 张' ($lblCount.Text -eq '显示 135 / 135 套 · 1349 张') $lblCount.Text
        $wallVis = @($script:WallCards | Where-Object { $_.Panel.Visible }).Count
        __T '壁纸卡片 135 张全部可见' ($script:WallCards.Count -eq 135 -and $wallVis -eq 135) "cards=$($script:WallCards.Count) vis=$wallVis"
        __T '默认选中首套 D001' ($script:SelSid -eq 'D001' -and $script:SelSet -ne $null) "SelSid=$($script:SelSid)"
        __T '选中标题与序号文案' ($lblWallTitle.Text -like 'D001*' -and $lblImgIdx.Text -match '^第 \d+ / \d+ 张$') "$($lblWallTitle.Text) | $($lblImgIdx.Text)"
        $pv = $wallPreview.Image
        __T '预览图按预览框尺寸缩小解码（非 4K 原图）' ($pv -ne $null -and $pv.Width -le $wallPreview.Width -and $pv.Height -le $wallPreview.Height) ("img={0}x{1} box={2}x{3}" -f $pv.Width, $pv.Height, $wallPreview.Width, $wallPreview.Height)
        $p1 = Get-PreviewBitmap $script:SelFullPath ([int]$wallPreview.Width) ([int]$wallPreview.Height)
        __T '预览缓存命中返回同一 Bitmap 实例' ([object]::ReferenceEquals($p1, $wallPreview.Image)) ''
        $swp = [System.Diagnostics.Stopwatch]::StartNew()
        $p2 = Get-PreviewBitmap $script:SelFullPath ([int]$wallPreview.Width) ([int]$wallPreview.Height)
        $swp.Stop()
        __T '缓存命中耗时 ≤ 5ms' ($swp.ElapsedMilliseconds -le 5) "$($swp.ElapsedMilliseconds)ms"
        __T 'D 类桌面/锁屏/同时/打开文件夹按钮全部可见' ($btnSetDesktop.Visible -and $btnSetLock.Visible -and $btnSetBoth.Visible -and $btnOpenSetFolder.Visible -and $btnWallRandom.Visible) ''
        __T 'D 类随机按钮文案 随机一张设为桌面' ($btnWallRandom.Text -eq '随机一张设为桌面') $btnWallRandom.Text

        # ---- 3.4 分类筛选与操作按钮 ----
        $expect = @{ D = 10; P = 18; HD = 28; L = 107; ALL = 135 }
        $tabOk = $true; $detail = ''
        $pRandom = ''; $pBtns = $false
        foreach ($k in @('D', 'P', 'HD', 'L', 'ALL')) {
            $script:WallFilter = $k
            Update-TabStyles $script:WallTabButtons $k
            Update-WallFilter
            $n = @($script:WallCards | Where-Object { $_.Panel.Visible }).Count
            if ($n -ne $expect[$k]) { $tabOk = $false; $detail += "$k=$n " }
            if ($k -eq 'P') {
                $pRandom = [string]$btnWallRandom.Text
                $pBtns = ($btnSetDesktop.Visible -and $btnSetLock.Visible -and $btnSetBoth.Visible -and $btnWallRandom.Visible)
                if ($script:SelSet -eq $null -or [string]$script:SelSet.Cat -ne 'P') { $tabOk = $false; $detail += 'P选中不是P类 ' }
            }
        }
        __T '壁纸分类筛选计数 D10/P18/HD28/L107/ALL135' $tabOk $detail
        __T 'P 类三项操作按钮仍全部可见' $pBtns ''
        __T 'P 类随机按钮文案为 随机一张设为锁屏' ($pRandom -eq '随机一张设为锁屏') $pRandom

        # ---- 3.5 单图套 / 多图套翻页 ----
        $single = $null
        foreach ($s in $script:WallSets) { if ($s.Files.Count -eq 1) { $single = $s; break } }
        if ($single) {
            Select-WallSet $single.Id
            __T '单图套上一张/下一张禁用' ((-not $btnPrevImg.Enabled) -and (-not $btnNextImg.Enabled)) "set=$($single.Id)"
            __T '单图套序号为 第 1 / 1 张' ($lblImgIdx.Text -eq '第 1 / 1 张') $lblImgIdx.Text
        }
        else { __T '存在单图壁纸套' $false '未找到单图套' }
        $multi = $null
        foreach ($s in $script:WallSets) { if ($s.Files.Count -ge 2) { $multi = $s; break } }
        if ($multi) {
            Select-WallSet $multi.Id
            __T '多图套上一张/下一张启用' ($btnPrevImg.Enabled -and $btnNextImg.Enabled) "set=$($multi.Id) files=$($multi.Files.Count)"
        }
        else { __T '存在多图壁纸套' $false '未找到多图套' }

        # ---- 3.6 壁纸搜索与空状态 ----
        $script:WallFilter = 'ALL'; Update-TabStyles $script:WallTabButtons 'ALL'; Update-WallFilter
        $script:PhActive = $false
        $txtSearch.Text = 'zzzzzz'; Update-WallFilter
        __T '壁纸无结果 → 计数 0 / 135 套' ($lblCount.Text -like '显示 0 / 135 套*') $lblCount.Text
        __T '壁纸无结果 → 空状态卡片显示且文案正确' ($emptyPanel.Visible -and $lblEmptyTitle.Text -eq '没有找到匹配的壁纸' -and $lblEmptyHint.Text -match '清空搜索') "visible=$($emptyPanel.Visible) title=$($lblEmptyTitle.Text)"
        $shot2 = __Shot (Join-Path $env:TXW_TEST_SHOT '空状态_壁纸.png')
        $txtSearch.Text = ''; Update-WallFilter
        __T '壁纸清空搜索 → 恢复 135 套且空状态隐藏' ($lblCount.Text -eq '显示 135 / 135 套 · 1349 张' -and -not $emptyPanel.Visible) "$($lblCount.Text) emptyVis=$($emptyPanel.Visible)"
        $txtSearch.Text = '海边'; Update-WallFilter
        $nSearch = @($script:WallCards | Where-Object { $_.Panel.Visible }).Count
        __T '壁纸关键词搜索 海边 → 命中 1~134 套' ($nSearch -ge 1 -and $nSearch -lt 135) "n=$nSearch"
        $txtSearch.Text = ''; Update-WallFilter

        # ---- 3.7 后端工具函数与缓存 ----
        $saveLock = $script:CurLockPath; $saveLast = $script:LastLockWall
        $script:CurLockPath = 'C:\Windows\Web\Screen\TxwLock_20261220_231007_753.jpg'
        $script:LastLockWall = ''
        $n1 = Get-LockShortName
        $script:LastLockWall = (Join-Path $WallpaperLib '横屏电脑壁纸\x\D002_测试\02.jpg')
        $n2 = Get-LockShortName
        $script:CurLockPath = $saveLock; $script:LastLockWall = $saveLast
        __T '锁屏短名：无状态记录时不暴露 TxwLock_ 文件名' ($n1 -eq '自定义锁屏图（12-20 23:10 设置）') $n1
        __T '锁屏短名：有记录时映射为壁纸短名 D002/02.jpg' ($n2 -eq 'D002/02.jpg') $n2
        $n3 = Get-ShortWallName (Join-Path $WallpaperLib '横屏电脑壁纸\a\D001_海边贝壳\01.jpg')
        __T '桌面壁纸短名规则 D001/01.jpg' ($n3 -eq 'D001/01.jpg') $n3
        $f1 = Get-UIFont 9; $f2 = Get-UIFont 9
        __T '字体缓存复用同一 Font 实例' ([object]::ReferenceEquals($f1, $f2) -and $script:FontCache.Count -ge 1 -and $script:FontCache.Count -le 20) "cache=$($script:FontCache.Count)"
        $rkBtn = [string]$btnRandom.RoundKey; $rkPv = [string]$wallPreview.RoundKey
        __T '圆角 Region 缓存键（RoundKey）生效' (($rkBtn -match '^\d+x\d+r\d+$') -and ($rkPv -match '^\d+x\d+r\d+$')) "$rkBtn / $rkPv"

        # 第三轮：集中日志 / 状态写入新路径 / 文件夹打开容错
        $logOrig = $script:LogFile
        $tmpLog = Join-Path $env:TEMP ('txw_test_log_' + $PID + '.log')
        $logOk = $false; $logText = ''
        try {
            if (Test-Path -LiteralPath $tmpLog) { Remove-Item -LiteralPath $tmpLog -Force }
            $script:LogFile = $tmpLog
            Write-AppLog 'INFO' '运行时日志测试'
            Write-AppLog 'ERROR' "多行`n消息"
            if (Test-Path -LiteralPath $tmpLog) {
                $logText = [System.IO.File]::ReadAllText($tmpLog, [System.Text.Encoding]::UTF8)
                $logOk = ($logText -match '\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[INFO\] 运行时日志测试') -and ($logText -match '\[ERROR\] 多行 \| 消息')
            }
        }
        catch { $logText = $_.Exception.Message }
        finally {
            $script:LogFile = $logOrig
            try { if ((Test-Path -LiteralPath $tmpLog) -and ([System.IO.Path]::GetFileName($tmpLog) -like 'txw_test_log_*.log')) { Remove-Item -LiteralPath $tmpLog -Force } } catch { }
        }
        __T 'Write-AppLog 写入带时间戳/级别日志并折叠换行' $logOk (($logText -replace "`n", ' / ').Trim())

        $stateOrig = $script:WallStateFile; $lockOrig = $script:LastLockWall
        $tmpStateDir = Join-Path $env:TEMP ('txw_test_state_' + $PID)
        $stateOk = $false; $stateDetail = ''
        try {
            $tmpRootFull = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
            $tmpStateFull = [System.IO.Path]::GetFullPath($tmpStateDir)
            if (-not $tmpStateFull.StartsWith($tmpRootFull, [System.StringComparison]::OrdinalIgnoreCase)) { throw '临时状态目录路径异常' }
            $script:WallStateFile = Join-Path $tmpStateDir 'sub\wall_state.json'
            Save-LockWallState 'C:\Test\D001\01.jpg'
            $exists = Test-Path -LiteralPath $script:WallStateFile
            $obj = $null
            if ($exists) { $obj = Get-Content -LiteralPath $script:WallStateFile -Raw -Encoding UTF8 | ConvertFrom-Json }
            $stateOk = ($exists -and $obj -and ([string]$obj.lock -eq 'C:\Test\D001\01.jpg') -and [bool]$obj.updated -and ($script:LastLockWall -eq 'C:\Test\D001\01.jpg'))
            $stateDetail = "exists=$exists lock=$($obj.lock) updated=$($obj.updated)"
        }
        catch { $stateDetail = $_.Exception.Message }
        finally {
            $script:WallStateFile = $stateOrig; $script:LastLockWall = $lockOrig
            try { if ((Test-Path -LiteralPath $tmpStateDir) -and ([System.IO.Path]::GetFileName($tmpStateDir) -like 'txw_test_state_*')) { Remove-Item -LiteralPath $tmpStateDir -Recurse -Force } } catch { }
        }
        __T 'Save-LockWallState 自动建目录并写入状态（新路径）' $stateOk $stateDetail
        $missingExplorer = Join-Path $env:TEMP ('txw_missing_dir_' + $PID)
        __T 'Open-InExplorer 对不存在目录安全返回 false' (-not (Open-InExplorer $missingExplorer)) $missingExplorer

        # ---- 3.7b v3.2.0：设置读写 / 壁纸库导入核心 / Zip Slip 防护 ----
        $setTmp = Join-Path $env:TEMP ('txw_test_settings_' + $PID + '.json')
        $setOk = $false; $setDetail = ''
        try {
            $c0 = New-DefaultSettings
            $c0.mode = 'wall'; $c0.iconFilter = '05'; $c0.wallFilter = 'P'; $c0.wallpaperLib = 'C:\Test\Library'; $c0.lastWallSet = 'D001'
            $c0.window = [pscustomobject]@{ x = 20; y = 30; w = 1300; h = 880; maximized = $true }
            Write-SettingsFile $setTmp $c0
            $c1 = Read-SettingsFile $setTmp
            $setOk = ($c1.mode -eq 'wall' -and $c1.iconFilter -eq '05' -and $c1.wallFilter -eq 'P' -and $c1.wallpaperLib -eq 'C:\Test\Library' -and $c1.lastWallSet -eq 'D001' -and $c1.window.w -eq 1300 -and [bool]$c1.window.maximized)
            $setDetail = "mode=$($c1.mode) filter=$($c1.iconFilter) lib=$($c1.wallpaperLib) win=$($c1.window.w)"
        }
        catch { $setDetail = $_.Exception.Message }
        finally {
            try { if ((Test-Path -LiteralPath $setTmp) -and ([System.IO.Path]::GetFileName($setTmp) -like 'txw_test_settings_*.json')) { Remove-Item -LiteralPath $setTmp -Force } } catch { }
        }
        __T '设置 settings.json 读写往返（模式/筛选/壁纸库/壁纸套/窗口）' $setOk $setDetail

        $impTmpDir = Join-Path $env:TEMP ('txw_test_import_' + $PID)
        $archiveOk = $false; $archiveDetail = ''
        $replaceOk = $false; $replaceDetail = ''
        try {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $srcBase = Join-Path $impTmpDir 'src'
            $srcLibDir = Join-Path $srcBase '田曦薇壁纸库'
            $srcMeta = Join-Path $srcLibDir '00_总览'
            [void](New-Item -ItemType Directory -Path $srcMeta -Force)
            [System.IO.File]::WriteAllText((Join-Path $srcMeta '壁纸库清单.json'), '[]', (New-Object System.Text.UTF8Encoding($false)))
            [System.IO.File]::WriteAllText((Join-Path $srcLibDir 'hello.txt'), 'ok', (New-Object System.Text.UTF8Encoding($false)))
            $zipFile = Join-Path $impTmpDir 'pack.zip'
            [System.IO.Compression.ZipFile]::CreateFromDirectory($srcBase, $zipFile)
            $tgt = [System.IO.Path]::GetFullPath((Join-Path $impTmpDir 'out\田曦薇壁纸库'))
            $root = Expand-WallpaperArchive $zipFile $tgt $null
            $manifestFile = Join-Path $root '00_总览\壁纸库清单.json'
            $root2 = Get-WallpaperManifestRoot (Join-Path $tgt '00_总览\壁纸库清单.json')
            $archiveOk = ($root -eq $tgt -and (Test-Path -LiteralPath $manifestFile) -and (Test-Path -LiteralPath (Join-Path $root 'hello.txt')) -and $root2 -eq $tgt)
            $badZip = Join-Path $impTmpDir 'bad.zip'
            $za = [System.IO.Compression.ZipFile]::Open($badZip, [System.IO.Compression.ZipArchiveMode]::Create)
            $entry = $za.CreateEntry('../evil.txt')
            $sw = New-Object System.IO.StreamWriter($entry.Open())
            $sw.Write('x'); $sw.Dispose(); $za.Dispose()
            $blocked = $false
            try { [void](Expand-WallpaperArchive $badZip (Join-Path $impTmpDir 'out2\lib') $null) } catch { $blocked = $true }
            $archiveOk = $archiveOk -and $blocked
            $archiveDetail = "root=$root manifestRoot=$root2 blocked=$blocked"
            # v3.2.0 绝对路径/盘符条目同样必须被拒绝，且不得影响已有壁纸库
            $badAbsZip = Join-Path $impTmpDir 'bad_abs.zip'
            $za2 = [System.IO.Compression.ZipFile]::Open($badAbsZip, [System.IO.Compression.ZipArchiveMode]::Create)
            $entry2 = $za2.CreateEntry('C:/evil_abs.txt')
            $sw2 = New-Object System.IO.StreamWriter($entry2.Open())
            $sw2.Write('x'); $sw2.Dispose(); $za2.Dispose()
            $absBlocked = $false
            try { [void](Expand-WallpaperArchive $badAbsZip $tgt $null) } catch { $absBlocked = $true }
            $archiveDetail += " absBlocked=$absBlocked"
            __T '壁纸库 ZIP 绝对路径/盘符条目被拦截且旧库不受影响' ($absBlocked -and (Test-Path -LiteralPath (Join-Path $tgt 'hello.txt'))) "absBlocked=$absBlocked"
            # v3.2.0 事务式替换：对已存在的目标再次导入应替换内容、清理备份目录且不留旧文件
            $srcBase2 = Join-Path $impTmpDir 'src2'
            $srcLibDir2 = Join-Path $srcBase2 '田曦薇壁纸库'
            $srcMeta2 = Join-Path $srcLibDir2 '00_总览'
            [void](New-Item -ItemType Directory -Path $srcMeta2 -Force)
            [System.IO.File]::WriteAllText((Join-Path $srcMeta2 '壁纸库清单.json'), '[]', (New-Object System.Text.UTF8Encoding($false)))
            [System.IO.File]::WriteAllText((Join-Path $srcLibDir2 'hello2.txt'), 'ok2', (New-Object System.Text.UTF8Encoding($false)))
            $zipFile2 = Join-Path $impTmpDir 'pack2.zip'
            [System.IO.Compression.ZipFile]::CreateFromDirectory($srcBase2, $zipFile2)
            $rootR = Expand-WallpaperArchive $zipFile2 $tgt $null
            $bakDirs = @(Get-ChildItem -LiteralPath (Split-Path $tgt -Parent) -Directory -Filter ((Split-Path $tgt -Leaf) + '.bak_*') -ErrorAction SilentlyContinue)
            $replaceOk = ($rootR -eq $tgt -and (Test-Path -LiteralPath (Join-Path $tgt 'hello2.txt')) -and (-not (Test-Path -LiteralPath (Join-Path $tgt 'hello.txt'))) -and ($bakDirs.Count -eq 0))
            $replaceDetail = "root=$rootR oldGone=$(-not (Test-Path -LiteralPath (Join-Path $tgt 'hello.txt'))) newOk=$(Test-Path -LiteralPath (Join-Path $tgt 'hello2.txt')) bak=$($bakDirs.Count)"
        }
        catch { $archiveDetail = $_.Exception.Message; if (-not $replaceDetail) { $replaceDetail = $_.Exception.Message } }
        finally {
            try { if ((Test-Path -LiteralPath $impTmpDir) -and ([System.IO.Path]::GetFileName($impTmpDir) -like 'txw_test_import_*')) { Remove-Item -LiteralPath $impTmpDir -Recurse -Force } } catch { }
        }
        __T '壁纸库分享包 ZIP 解压/清单定位/Zip Slip 拦截' $archiveOk $archiveDetail
        __T '壁纸库 ZIP 重复导入：旧库备份、新库就位并清理备份' $replaceOk $replaceDetail

        # 预览缓存 LRU 上限：额外加载 17 张不同图片后仍 ≤ 16
        $cands = New-Object System.Collections.ArrayList
        foreach ($s in $script:WallSets) {
            foreach ($f in $s.Files) {
                if ($cands.Count -lt 17) { [void]$cands.Add((Join-Path $WallpaperLib (Join-Path $s.Dir $f))) }
            }
            if ($cands.Count -ge 17) { break }
        }
        $okLoad = $true
        foreach ($p in $cands) { $b = Get-PreviewBitmap $p 160 120; if (-not $b) { $okLoad = $false } }
        __T '预览缓存 LRU 淘汰：加载 17 张后容量 ≤ 16' ($okLoad -and $script:PreviewCache.Count -le 16) "count=$($script:PreviewCache.Count) loadOk=$okLoad"
        $wallAfter = $wallPreview.Image
        __T '淘汰缓存时不会 Dispose 当前预览图' ($wallAfter -ne $null) ''

        # ---- 3.8 模式往返 ----
        __T '空状态_图标 截图成功' $shot1 (Join-Path $env:TXW_TEST_SHOT '空状态_图标.png')
        __T '空状态_壁纸 截图成功' $shot2 (Join-Path $env:TXW_TEST_SHOT '空状态_壁纸.png')
        Set-Mode 'icons'
        [System.Windows.Forms.Application]::DoEvents()
        __T '返回图标模式正常' ($script:Mode -eq 'icons' -and $content.Visible -and -not $wallPanel.Visible -and $lblCount.Text -eq '显示 78 / 78 套') "$($lblCount.Text)"
        Set-Mode 'wall'
        [System.Windows.Forms.Application]::DoEvents()
        __T '再次切入壁纸模式正常' ($script:Mode -eq 'wall' -and $lblCount.Text -eq '显示 135 / 135 套 · 1349 张') "$($lblCount.Text)"
        __T '切回壁纸模式后已选壁纸仍保留' ($script:SelSet -ne $null -and [bool]$script:SelSid) "SelSid=$($script:SelSid)"
    }
    catch {
        __T '测试钩子执行未抛异常' $false ($_.Exception.Message + ' @ ' + $_.InvocationInfo.ScriptLineNumber)
    }
    try {
        $pass = @($script:__tRes | Where-Object { $_.Pass }).Count
        $payload = [pscustomobject]@{ Total = $script:__tRes.Count; Passed = $pass; Failed = ($script:__tRes.Count - $pass); Items = $script:__tRes; FinishedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }
        [System.IO.File]::WriteAllText($testOut, ($payload | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { }
    try { $form.TopMost = $false } catch { }
    $form.Close()
})
'@
    # 副本必须与主脚本同目录：脚本以 $PSScriptRoot 定位 themes_v2.json / packs / ui_icons
    $tmpFile = Join-Path $Root ('_txw_test_run_' + $PID + '.ps1')
    $fullTmp = [System.IO.Path]::GetFullPath($tmpFile)
    $rootFull = [System.IO.Path]::GetFullPath($Root)
    if (-not $fullTmp.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase)) { throw '测试副本路径异常' }
    $injected = $src.Replace($anchor, $hook + "`n" + $anchor)
    [System.IO.File]::WriteAllText($fullTmp, $injected, (New-Object System.Text.UTF8Encoding($true)))
    $env:TXW_TEST_OUT = $JsonOut
    $env:TXW_TEST_SHOT = $ShotDir
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = 'powershell.exe'
        $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + $fullTmp + '"'
        $psi.UseShellExecute = $false
        $proc = [System.Diagnostics.Process]::Start($psi)
        if (-not $proc.WaitForExit(150000)) {
            try { $proc.Kill() } catch { }
            Add-Item '运行时' '测试进程在 150s 内结束' $false '超时被终止'
        }
        else {
            Add-Item '运行时' '测试进程正常退出' ($proc.ExitCode -eq 0) ("exit=" + $proc.ExitCode)
        }
    }
    finally {
        Remove-Item Env:\TXW_TEST_OUT -ErrorAction SilentlyContinue
        Remove-Item Env:\TXW_TEST_SHOT -ErrorAction SilentlyContinue
        if (-not $KeepTemp) {
            try { if ((Test-Path -LiteralPath $fullTmp) -and ([System.IO.Path]::GetFileName($fullTmp) -like '_txw_test_run_*.ps1')) { Remove-Item -LiteralPath $fullTmp -Force } } catch { }
        }
    }
    if (Test-Path -LiteralPath $JsonOut) {
        $rt = Get-Content -LiteralPath $JsonOut -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($it in $rt.Items) { Add-Item '运行时' ([string]$it.Name) ([bool]$it.Pass) ([string]$it.Detail) }
    }
    else { Add-Item '运行时' '读取运行时测试结果 JSON' $false '未生成 测试结果.json' }
}

# ============ 4. 汇总输出 ============
$all = @($script:Items)
$total = $all.Count; $passed = @($all | Where-Object { $_.Pass }).Count; $failed = $total - $passed
$report = [pscustomobject]@{
    Title     = '田曦薇 · 风格馆 自动化回归测试结果'
    RunAt     = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    Total     = $total
    Passed    = $passed
    Failed    = $failed
    AllPassed = ($failed -eq 0)
    Groups    = $all
}
[System.IO.File]::WriteAllText($JsonOut, ($report | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))

foreach ($it in $all) {
    $mark = if ($it.Pass) { '[PASS]' } else { '[FAIL]' }
    $line = '{0} [{1}] {2}' -f $mark, $it.Group, $it.Name
    if ($it.Detail) { $line += '  — ' + $it.Detail }
    Write-Host $line -ForegroundColor $(if ($it.Pass) { 'Green' } else { 'Red' })
}
Write-Host ''
Write-Host ('合计 {0} 项：通过 {1}，失败 {2}' -f $total, $passed, $failed) -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
Write-Host ('结果已写入：' + $JsonOut)
if ($failed -gt 0) { exit 1 }