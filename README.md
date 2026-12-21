<div align="center">
  <img src="ui_icons/app.png" width="104" alt="田曦薇 · 风格馆图标" />
  <h1>田曦薇 · 风格馆</h1>
  <p><strong>Windows 桌面图标风格与壁纸切换器</strong><br/>
  单文件 PowerShell + WinForms · 免安装 · 一键还原默认图标 · 本地优先</p>
  <p>
    <img src="https://img.shields.io/badge/Platform-Windows%2010%20%7C%2011-0078D6?style=flat-square&logo=windows11&logoColor=white" alt="Platform: Windows 10 | 11" />
    <img src="https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat-square&logo=powershell&logoColor=white" alt="PowerShell 5.1" />
    <img src="https://img.shields.io/badge/Tests-126%20assertions-brightgreen?style=flat-square" alt="Tests: 126 assertions" />
    <a href="../../releases/tag/v3.3.3"><img src="https://img.shields.io/badge/Release-v3.3.3-blue?style=flat-square" alt="Release: v3.3.3" /></a>
  </p>
  <p>
    <a href="../../releases/latest"><strong>下载最新 Release</strong></a> ·
    <a href="#快速开始">快速开始</a> ·
    <a href="#功能特性">功能特性</a> ·
    <a href="#命令行与配置">命令行</a> ·
    <a href="#测试与质量">测试与质量</a>
  </p>
</div>

> 面向 Windows 10/11 的桌面美化工具：在 **81 套图标风格**与 **135 套壁纸（1349 张）**之间快速切换，支持即时搜索、桌面/锁屏壁纸设置与一键恢复系统默认图标。**v3.3.0 起完整发行包内嵌壁纸库，下载解压后双击即用，无需再单独下载或导入壁纸库**；**v3.3.1 起自动体检 `Custom.theme`**，发现第三方美化工具写入的非标准 `.A`/`.W` 段会自动备份并修复（防止 explorer 在 DUI70/DirectUI 加载主题时崩溃）；界面以普通权限运行，仅在切换图标或设置锁屏时按需弹出 UAC，支持 PerMonitorV2 跨显示器 DPI 自动重建、应用内导入壁纸库、设置记忆与双击启动，资源全部本地读取，不覆盖系统图标文件、不联网。

---

## 预览

| 图标模式 | 壁纸模式 · 全部 | 壁纸模式 · 竖屏手机 |
| :---: | :---: | :---: |
| <img src="预览图/界面预览_图标模式.png" width="360" alt="图标模式界面预览" /> | <img src="预览图/界面预览_壁纸模式.png" width="360" alt="壁纸模式（全部）界面预览" /> | <img src="预览图/界面预览_壁纸模式_手机.png" width="360" alt="壁纸模式（竖屏手机）界面预览" /> |

> 注：以上预览图与 `测试/截图/` 均为 v3.3.0 在 Windows 11 / PowerShell 5.1 / 150% DPI（3840×2160）下实机重生成的画面，底部包含「使用帮助 / 导入壁纸库 / 素材声明」入口。

<details>
<summary>查看空状态卡片实拍截图</summary>
<p align="center">
  <img src="测试/截图/空状态_图标.png" width="560" alt="图标模式无搜索结果空状态" />
  <img src="测试/截图/空状态_壁纸.png" width="560" alt="壁纸模式无搜索结果空状态" />
</p>
</details>

## 目录

- [快速开始](#快速开始)
- [功能特性](#功能特性)
- [使用指南](#使用指南)
- [命令行与配置](#命令行与配置)
- [项目结构](#项目结构)
- [设计理念与性能](#设计理念与性能)
- [测试与质量](#测试与质量)
- [更新记录与 Release](#更新记录与-release)
- [常见问题](#常见问题)
- [已知限制与后续路线](#已知限制与后续路线)
- [参与贡献](#参与贡献)
- [许可与声明](#许可与声明)

## 快速开始

### 方式一：下载 Release（推荐）

1. 打开 [Releases](../../releases/latest)，下载最新完整发行包 `TianXiwei-Style-Gallery-v3.3.3.zip`（已内嵌 `田曦薇壁纸库/`，135 套 / 1349 张壁纸，单个压缩包约 950 MB）。
2. 解压到任意可写目录（例如 `D:\Tools\TianXiweiStyleGallery`）；请确保解压后的目录结构与压缩包一致，`Start-Gallery.cmd`、`图标风格切换器_v2.ps1` 与 `田曦薇壁纸库\` 位于同一层。
3. **双击 `Start-Gallery.cmd`** 即可启动（自动定位主脚本并隐藏 PowerShell 控制台）；也可以右键 `图标风格切换器_v2.ps1` → **使用 PowerShell 运行**，或在终端执行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\图标风格切换器_v2.ps1"
```

4. 启动后界面以**普通权限**运行，不会再一打开就要求管理员权限；只有点击图标风格卡片或锁屏壁纸按钮时，才会弹出 UAC 授权小窗口，仅将对应写入动作交给临时管理员辅助进程。
5. 切到「壁纸」即可浏览全部 135 套内置壁纸，**无需导入、无需另放目录**；程序会自动优先识别 `程序目录\田曦薇壁纸库\`。

> **关于壁纸库（v3.3.0 起内嵌）**：完整发行包已直接包含 135 套 / 1349 张壁纸，下载解压后打开即用。旧版独立资源 `TianXiwei-Wallpaper-Library-v1.0.zip` 仍保留在 v3.1.0 Release，供已有精简版/历史用户使用；如使用源码克隆或仅含程序的精简目录，仍可通过底栏「导入壁纸库」选择分享包 ZIP 或已解压文件夹，或使用 `-WallpaperDir <目录>` / 环境变量 `TXW_WALLPAPER_LIB`。
>
> **版权提示**：内嵌壁纸库与独立分享包内容一致，仅供粉丝个人欣赏与个人桌面美化使用，**严禁商用、二次分发或冒充原创**；素材版权归田曦薇女士、摄影师、工作室及原发布平台等权利人所有。下载即表示已阅读并同意 [壁纸库版权声明.md](壁纸库版权声明.md)。

### 方式二：从仓库克隆

仓库已公开，可直接通过 HTTPS 克隆（无需配置 SSH Key）：

```powershell
git clone https://github.com/Jinny168/vivian-tian-xiwei-style-gallery.git
cd vivian-tian-xiwei-style-gallery
.\Start-Gallery.cmd
```

### 环境要求

| 项目 | 要求 |
| --- | --- |
| 操作系统 | Windows 10（1703+，推荐 1809+）/ Windows 11（x64）；旧版系统自动回退为系统级 DPI 感知 |
| 运行时 | Windows PowerShell 5.1（系统自带 `powershell.exe`） |
| 权限 | 界面与壁纸设置以普通权限运行；**切换图标风格**与**设置锁屏壁纸**时按需 UAC 短暂提权，用户取消不影响应用继续使用 |
| 第三方依赖 | 无；无需安装 PowerShell 模块、.NET SDK 或外部程序 |
| 磁盘空间 | 完整发行包解压后约 940 MB（程序 + 图标包约 115 MB，内置壁纸库约 825 MB）；无需额外导入临时空间。若单独导入 `TianXiwei-Wallpaper-Library-v1.0.zip`，临时目录需额外约 825 MB |
| 显示分辨率 | 建议 1280×720 及以上（逻辑窗口最小 1120×720；按窗口所在显示器 DPI 等比缩放，跨显示器拖动后自动重建界面） |

> 请使用 `powershell.exe`（5.1）而不是 PowerShell 7（`pwsh`）启动；`-Snapshot` 只读预览、`-List`、`-Doctor` 不会触发提权或写入用户设置。下载的 `.ps1` 未经代码签名，首次运行可能出现 SmartScreen 或「是否运行脚本」提示，确认来源为本仓库 Release 后允许即可。

## 功能特性

| 能力 | 说明 |
| --- | --- |
| 81 套图标风格 | 覆盖古风、新中式、杂志、复古、甜酷、清冷、元气、梦幻、红毯、日常 10 个分类；每套包含预览图与 9 类系统图标（回收站空/满、此电脑、用户文件、网络、控制面板、文件夹、C/D/E 盘） |
| 一键还原默认 | 置顶「Windows · 默认图标」卡片，随时恢复系统原版 `imageres.dll` 图标，不覆盖系统文件 |
| 主题文件体检 | v3.3.1 起切换图标与启动时自动检查 `%LOCALAPPDATA%\Microsoft\Windows\Themes\Custom.theme`；被第三方美化工具写成非标准 `.A`/`.W` 段或乱码值时先备份再修复（原编码写回、报告缺失资源）；也可用 `-RepairTheme` 手动执行，`-Doctor` 输出体检结果 |
| 135 套壁纸 / 1349 张 | 支持全部、横屏电脑、竖屏手机、全部高清、旧版精选 5 个分类标签，张数实时统计；**v3.3.0 完整发行包已内嵌壁纸库，解压后打开即用** |
| 桌面 + 锁屏完整链路 | 支持设为桌面壁纸、设为锁屏壁纸、同时设为桌面和锁屏；锁屏副本通过 `TxwLock_*.jpg` + `PersonalizationCSP` 设置 |
| 最小权限架构 | v3.2.0 起界面始终以普通权限启动；切换图标风格仅临时提权写入注册表，随后由普通权限进程重启 `explorer.exe`；设置锁屏通过 `-SetLock` 辅助进程按需提权，结果经 `helper_result.json` 回传，取消 UAC 会给出明确提示 |
| 内置壁纸库 · 下载即用 | v3.3.0 起完整发行包直接附带 `田曦薇壁纸库/`；程序按「`-WallpaperDir` → 环境变量 → 已保存自定义路径 → **程序目录内置壁纸库** → `图片\田曦薇壁纸库` → 已知文件夹回退」解析，首次打开自动识别内置库，无需导入步骤、无需联网，也不依赖「图片」目录 |
| 应用内导入壁纸库 | 底栏「导入壁纸库」选择分享包 ZIP；壁纸库缺失时，空状态卡片提供「导入分享包 ZIP / 选择已解压文件夹」。ZIP 逐条校验路径防止 Zip Slip，安全目录解压、自动定位清单并替换到 `图片\田曦薇壁纸库`；替换前先备份旧库、失败自动回滚；导入中防止重复触发；也可用命令行 `-ImportWallpaper`。适用于源码克隆、精简版或自定义壁纸库场景 |
| 设置记忆 | 自动保存并恢复上次模式（图标/壁纸）、图标分类筛选、壁纸分类筛选、最近选中的壁纸套、自定义壁纸库路径、窗口位置/大小与最大化状态到 `%LOCALAPPDATA%\TianXiweiStyleGallery\settings.json`；测试模式/`-Snapshot`/`-List`/`-Apply`/`-SetLock` 不读写真实设置，`-Doctor` 与 `-ImportWallpaper` 只读加载既有设置（导入仅更新壁纸库路径并保留其他字段） |
| 高 DPI 与多屏 | 启动优先声明 `SetProcessDpiAwarenessContext(PER_MONITOR_AWARE_V2)`，按窗口所在显示器 DPI 构建界面；跨显示器拖动触发 DPI 变化时，防抖检测并保存状态后以普通权限自动重建窗口（拖动中、导入中或模态对话框打开时延后检测），适配混合 DPI 多屏；旧系统回退 `SetProcessDPIAware`；最小窗口尺寸不超过所在工作区，底栏状态随窗口缩窄自动让位 |
| 即时搜索与筛选 | 搜索框输入即筛选（匹配标题、分类、标签）；卡片空状态为白色圆角提示卡；`Ctrl+F` / `Ctrl+E` 聚焦，`Esc` 先清空搜索再关闭窗口 |
| 随机切换 | 「随机」按钮或 `F5`：图标模式随机应用一套风格；壁纸模式按当前分类目标随机（手机类 → 锁屏，其余 → 桌面） |
| 单张浏览 | 壁纸预览区上一张/下一张（支持 `←` / `→`），单图套自动禁用翻页按钮 |
| 降低使用门槛 | 完整发行包内嵌壁纸库，下载解压后双击 `Start-Gallery.cmd` 即用；底栏提供「使用帮助」「导入壁纸库」；`-Doctor` 一键输出 PowerShell/系统/权限/壁纸库来源/主题文件体检/设置路径诊断；导入完成后自动进入壁纸模式「全部」分类 |
| 素材声明入口 | 底栏常驻「素材声明」可点击文字，一键打开 `壁纸库版权声明.md`；完整发行包与壁纸库分享包均附独立版权声明 |
| 可移植与可诊断 | 壁纸库走参数/环境变量/已保存路径/程序内置/已知文件夹多级解析；状态、设置与日志写入 `%LOCALAPPDATA%\TianXiweiStyleGallery`；关键失败路径写日志并 256KB 轮转 |
| 自动化回归 | 静态 38 + 命令行 10 + 运行时 75 条断言（含条件分支），覆盖最小权限参数/辅助结果、DPI 感知模式、设置往返、ZIP 导入 / Zip Slip / 重复导入事务替换、内置壁纸库自动识别与优先级、`-Doctor` 来源诊断与主题文件体检、`-RepairTheme` 修复/幂等/参数互斥、底栏布局、空状态圆角与操作、缓存与核心交互 |

## 使用指南

### 模式与快捷键

| 操作 | 快捷键 / 入口 | 说明 |
| --- | --- | --- |
| 切换图标 / 壁纸模式 | 顶部「图标」/「壁纸」分段按钮 | 按需懒加载；图标模式下会空闲分片预热壁纸卡片 |
| 聚焦搜索框 | `Ctrl+F` 或 `Ctrl+E` | 占位文字「搜索图标 / 壁纸…」；启动时不抢占焦点 |
| 清空搜索 / 关闭窗口 | `Esc` | 搜索框聚焦且有内容时先清空并恢复列表；再按一次或空搜索时关闭窗口；也可点搜索框右侧 `×` |
| 随机切换 | `F5` 或右上角「随机」 | 按当前模式与壁纸分类执行 |
| 壁纸翻页 | `←` / `→` 或预览区「上一张」「下一张」 | 仅壁纸模式；到达首尾自动循环 |
| 打开壁纸库 / 图标包目录 | 右上角「壁纸库」/「图标包」 | 完整发行包会打开程序目录下的内置 `田曦薇壁纸库`；壁纸库缺失时自动切到壁纸模式并显示带导入按钮的空状态卡片 |
| 导入壁纸库 | 底栏「导入壁纸库」或空状态卡片按钮 | 适用于精简版/源码克隆：底栏选择分享包 ZIP；空状态可选「导入分享包 ZIP」或「选择已解压文件夹」；导入成功后自动重启界面进入壁纸模式 |
| 使用帮助 | 底栏「使用帮助」 | 弹出快捷键、内置壁纸库说明、导入方式、数据位置与最新完整发行包下载地址 |
| 查看素材版权声明 | 底栏右下角「素材声明」 | 用记事本打开 `壁纸库版权声明.md`；文档缺失时在状态栏提示路径 |
| 聚焦窗口刷新状态 | 切换回窗口 | 自动重新读取当前桌面/锁屏壁纸并更新角标与胶囊提示 |

### 壁纸分类

| 标签 | 标识 | 内容 |
| --- | --- | --- |
| 全部 135 | `ALL` | 默认标签，全部横屏电脑 + 竖屏手机 + 旧版精选 |
| 横屏电脑 10 | `D` | 横屏电脑壁纸 |
| 竖屏手机 18 | `P` | 竖屏手机壁纸 |
| 全部高清 28 | `HD` | 横屏电脑 + 竖屏手机 |
| 旧版精选 107 | `L` | 旧版精选壁纸 |

- 所有分类都提供完整操作：**设为桌面壁纸**、**设为锁屏壁纸**、**同时设为桌面 + 锁屏壁纸**。
- 当前桌面/锁屏使用状态会以卡片角标和右侧胶囊显示；锁屏文件名显示为可读短名（如 `D001/01.jpg` 或 `自定义锁屏图（12-20 23:10 设置）`）。
- 壁纸库缺失或清单不存在时：状态栏计数显示「壁纸库未找到」、左侧显示「未找到壁纸库」空状态卡片（含「导入分享包 ZIP」「选择已解压文件夹」两个引导按钮）、右侧操作按钮禁用。
- 模式、图标/壁纸筛选、最近壁纸套、自定义壁纸库与窗口大小/位置会自动记忆，下次启动恢复；窗口最大化状态也会恢复。
- 在混合 DPI 多显示器之间拖动窗口时，应用会保存当前状态后自动以新显示器 DPI 重建界面（通常 0.5~1 秒内完成，期间可能闪一下）；若新显示器 DPI 与旧值一致则无动作。

### 壁纸库约定

- **默认位置**：完整发行包优先使用程序目录下的内置 `田曦薇壁纸库`（与主脚本同一层，例如 `D:\Tools\TianXiweiStyleGallery\田曦薇壁纸库`）；源码克隆或精简版回退到 Windows「图片」已知文件夹下的 `田曦薇壁纸库`（例如 `C:\Users\<用户名>\Pictures\田曦薇壁纸库`）。
- **覆盖顺序**：`-WallpaperDir` → 环境变量 `TXW_WALLPAPER_LIB` → `settings.json` 中保存的自定义壁纸库（清单有效时） → **程序目录 `田曦薇壁纸库`（完整发行包内置，存在清单时）** → `图片\田曦薇壁纸库`（存在清单时） → `%USERPROFILE%\Pictures\田曦薇壁纸库`（存在清单时） → `图片\田曦薇壁纸库` → 程序目录内置位置。移动/重命名完整发行包目录后内置壁纸库仍会自动跟随，无需修改配置。
- 应用内导入 ZIP 会替换默认位置 `图片\田曦薇壁纸库`（如已存在会先弹窗确认）；替换前先把旧库改名备份、新库就位后再清理备份，写入失败会尝试清理半成品并恢复旧库，极端情况下备份保留为 `田曦薇壁纸库.bak_*` 可在日志提示下手动恢复；选择已解压文件夹则只把该路径保存为自定义壁纸库，不复制文件。
- 清单文件：`00_总览\壁纸库清单.json`；程序同时读取 `00_总览\covers\`、`00_总览\thumbs\` 下的封面与缩略图。
- 分类图片目录（`横屏电脑壁纸\`、`竖屏手机壁纸\` 及 `01_…`～`12_…` 目录）由清单 `Dir` 字段直接引用，**不要改名或移动**。

## 命令行与配置

### 启动参数

| 参数 | 取值 | 说明 | 示例 |
| --- | --- | --- | --- |
| `-SnapMode` | `icons` / `wall` | 启动时进入的模式，默认 `icons` | `-SnapMode wall` |
| `-SnapFilter` | `ALL` / `D` / `P` / `HD` / `L` | 启动时选中的壁纸分类（配合壁纸模式或快照） | `-SnapMode wall -SnapFilter P` |
| `-SnapSet` | 壁纸套 ID（如 `D001`） | 启动时预选指定壁纸套 | `-SnapMode wall -SnapSet D001` |
| `-List` | — | 列出 81 套可用图标风格并退出 | `-List` |
| `-Apply` | 风格 ID / 名称 / `default` / `默认` | 命令行切换图标风格，执行后退出；`default` 还原 Windows 默认图标 | `-Apply 默认` |
| `-Snapshot` | PNG 路径 | 导出界面预览图（只读、不提权、不读写设置，开发与文档用） | `-Snapshot .\preview.png -SnapMode wall` |
| `-WallpaperDir` | 目录路径 | 指定壁纸库目录，覆盖默认已知文件夹与已保存路径 | `-WallpaperDir D:\Wallpapers\田曦薇壁纸库` |
| `-ImportWallpaper` | ZIP / 文件夹 / 清单 JSON 路径 | 导入壁纸库并写入 settings.json；ZIP 自动安全解压到 `图片\田曦薇壁纸库`；适合脚本化安装 | `-ImportWallpaper .\TianXiwei-Wallpaper-Library-v1.0.zip` |
| `-Doctor` | — | 输出版本、PowerShell/CLR、系统、当前是否管理员、壁纸库路径/来源/状态、主题文件体检、设置/日志路径并退出（完整发行包显示「壁纸库来源：程序内置（完整版）」） | `-Doctor` |
| `-RepairTheme` | — | 体检并修复 `%LOCALAPPDATA%\Microsoft\Windows\Themes\Custom.theme` 的非标准 `.A`/`.W` 段与乱码值：先备份再按原编码原子写回，输出移除段数与缺失资源；只读语义、不读写用户设置、无需管理员 | `-RepairTheme` |
| `-SetLock` | 图片路径 | 供 GUI/脚本调用的锁屏辅助入口；非管理员时自动 UAC 提权，管理员下执行并写入 `helper_result.json` | `-SetLock "D:\pic.jpg"` |
| `-RegistryOnly` | — | 内部辅助参数：仅与 `-Apply` 连用，只写图标注册表、不重启资源管理器（由非提权父进程负责刷新） | `-Apply D001 -RegistryOnly` |

- 环境变量 `TXW_WALLPAPER_LIB` 可作为 `-WallpaperDir` 的替代（参数优先级最高）。
- v3.2.0 起常规 GUI 启动**不再整进程提权**：界面以普通权限运行；`-Apply` 在非管理员下通过 UAC 启动带 `-RegistryOnly` 的临时辅助进程写注册表，再由普通权限父进程执行 `ie4uinit` 与重启资源管理器；设置锁屏通过 `-SetLock` 辅助进程完成。
- `-Snapshot`、`-List`、`-Doctor`、`-RepairTheme` 不触发提权；`-Snapshot` / `-List` / `-Apply` / `-SetLock` / `-RepairTheme` 不读写真实 `settings.json`；`-Doctor` 与 `-ImportWallpaper` 只读加载真实设置（`-ImportWallpaper` 仅更新 `wallpaperLib` 并保留既有模式/筛选/窗口字段）；测试环境变量 `TXW_TEST_OUT` 禁用界面自动保存与自动主题修复，`TXW_THEME_FILE` 可覆盖主题文件路径（仅测试用）。
- 启动前校验危险/非法参数与互斥组合：`-Apply` / `-SetLock` / `-ImportWallpaper` / `-WallpaperDir` 含引号或换行、`-SnapMode` 非 `icons|wall`、`-SnapFilter` 非枚举值、`-SnapSet` 含非法字符、`-RegistryOnly` 未搭配 `-Apply`、`-RepairTheme` 与其他操作同时使用等会直接报错退出。

### 常用示例

```powershell
# 直接进入壁纸模式，并选中「竖屏手机」分类
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\图标风格切换器_v2.ps1" -SnapMode wall -SnapFilter P

# 列出所有图标风格
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\图标风格切换器_v2.ps1" -List

# 命令行还原 Windows 默认图标
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\图标风格切换器_v2.ps1" -Apply 默认

# 导出界面预览（不提权，只读）
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\图标风格切换器_v2.ps1" -Snapshot ".\预览图\界面预览_图标模式.png"

# 环境诊断（版本、PowerShell、权限、壁纸库、主题文件体检与日志路径）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\图标风格切换器_v2.ps1" -Doctor

# 修复被第三方美化工具写坏的主题文件（非标准 .A/.W 段；自动备份原文件）
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\图标风格切换器_v2.ps1" -RepairTheme

# 命令行导入下载的壁纸库分享包 ZIP（自动解压到 图片\田曦薇壁纸库）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\图标风格切换器_v2.ps1" -ImportWallpaper ".\TianXiwei-Wallpaper-Library-v1.0.zip"
```

### 数据与日志位置

| 数据 | 位置 | 说明 |
| --- | --- | --- |
| 壁纸库 | 完整发行包：`程序目录\田曦薇壁纸库`（自动识别）；精简版/源码克隆：`图片\田曦薇壁纸库`（或 `-WallpaperDir` / `TXW_WALLPAPER_LIB` / settings.json） | 内置壁纸库随完整发行包解压目录移动；外部壁纸库为只读资源，可在应用内导入 Release 分享包 ZIP 或指定已解压文件夹 |
| 版权声明 | `壁纸库版权声明.md`（与主脚本同目录） | 壁纸库权利归属、允许的个人使用方式、禁止行为与删除通道；底栏「素材声明」可直接打开 |
| 用户设置 | `%LOCALAPPDATA%\TianXiweiStyleGallery\settings.json` | 模式、图标/壁纸筛选、最近壁纸套、自定义壁纸库、窗口位置/大小/最大化、DPI 重建时间戳；临时写入 `.tmp` 后原子替换 |
| 壁纸状态 | `%LOCALAPPDATA%\TianXiweiStyleGallery\wall_state.json` | 记录最近一次锁屏来源；首次启动兼容读取旧版脚本目录 `wall_state.json` |
| 提权结果 | `%LOCALAPPDATA%\TianXiweiStyleGallery\helper_result.json` | 锁屏辅助进程回传 `{ ok, action, message, at }`，供 GUI 读取错误原因；每次锁屏操作前清理旧文件 |
| 运行日志 | `%LOCALAPPDATA%\TianXiweiStyleGallery\app.log` | 带时间戳与级别；超过 256KB 轮转为 `app.log.old` |
| 图标风格清单 | `themes_v2.json` | 81 套风格 ID、名称、分类、预览图相对路径 |
| 图标包 | `packs\<ID>\` | 每套预览图 + 9 个 `.ico` 图标文件 |
| 系统主题文件 | `%LOCALAPPDATA%\Microsoft\Windows\Themes\Custom.theme` | 由 Windows 维护；v3.3.1 起切换图标与启动时自动体检，含非标准 `.A`/`.W` 段或乱码值时先备份（`Custom.theme.bak-yyyyMMdd-HHmmss`）再修复；`-RepairTheme` 可手动执行 |

## 项目结构

```text
IconStyles/
├─ Start-Gallery.cmd          # 双击启动器（ASCII，自动定位 *_v2.ps1 并隐藏控制台）
├─ 图标风格切换器_v2.ps1     # 主程序（单文件 PowerShell 5.1 + WinForms）
├─ themes_v2.json            # 81 套图标风格清单
├─ packs/                    # 图标包资源（81 套 × 预览图与图标）
├─ ui_icons/                 # app.ico / app.png / search.png
├─ default_preview.png       # 「Windows · 默认图标」卡片预览
├─ 预览图/                    # 界面预览图（由 -Snapshot 生成）
├─ 测试/                      # 回归测试.ps1、测试结果.json、截图/
├─ README.md
├─ CHANGELOG.md              # 版本更新记录（Keep a Changelog 风格）
├─ 壁纸库版权声明.md          # 内嵌壁纸库、分享包与壁纸素材的版权/个人使用声明
├─ v3.3.1_主题文件异常修复报告.md # 本轮 Custom.theme 非标准 .A/.W 段修复记录
├─ v3.3.0_迭代升级报告.md      # 上一轮壁纸库内嵌完整发行包与下载即用记录
├─ v3.2.0_迭代升级报告.md      # 最小权限、跨屏 DPI、导入与设置记忆记录
├─ v3.1.0_迭代升级报告.md      # 上一轮高 DPI 适配、壁纸库分享与测试记录
├─ 审计与优化报告.md          # 第二轮：前后端审计与性能基准
├─ 深度审计计划.md            # 第三轮：历史回顾、审计范围与出口标准
├─ 对标与迭代升级报告.md      # 第三轮：互联网对标、深度审计发现与升级记录
├─ .gitignore / .gitattributes
└─ 归档/                      # 旧版 v1、旧图标/旧预览、停用 HTML、各轮脚本备份
```

> 归档目录仅保留历史回溯用途；日常运行需要主脚本、`themes_v2.json`、`packs/`、`ui_icons/`、`default_preview.png`，完整发行包还包含同目录下的 `田曦薇壁纸库/`（约 825 MB；因版权原因不提交到 Git 源码仓库，随 Release 完整包分发，也可用独立分享包或自定义目录替代）。

## 设计理念与性能

### 设计原则

- **零安装、单文件、下载即用**：主程序只有一个 `.ps1`，依赖系统自带 PowerShell 5.1 与 WinForms；完整发行包已内嵌壁纸库，解压后双击 `Start-Gallery.cmd` 即可使用，无需安装、无需另行导入或联网下载。
- **最小权限**：界面进程默认普通权限，只有图标注册表写入与锁屏设置分别经 `-RegistryOnly` / `-SetLock` 临时提权；提权动作不碰资源管理器重启，失败或取消通过退出码与 `helper_result.json` 回传。
- **不覆盖系统文件**：图标包存放于 `packs/`，通过当前用户/本机图标注册表指向外置 `.ico`；默认卡片可一键还原。
- **本地优先、可移植**：壁纸与图标资源全部本地读取；设置/状态/日志统一放 `%LOCALAPPDATA%\TianXiweiStyleGallery`，壁纸库支持程序内置、参数、环境变量、应用内导入与设置记忆多级解析。
- **失败可诊断**：关键成功/失败路径写入集中日志，避免依赖静默 `catch`；新增 `-Doctor` 环境自检、应用内「使用帮助」与导入进度提示。

### 性能优化

- **按需懒加载 + 空闲预热**：启动只构建当前模式的卡片；图标模式下 `WallWarmTimer` 每 100ms 分片建 8 张壁纸卡片（约 1.8s 完成），首次点「壁纸」不再一次性卡顿。
- **预览缩放 + LRU 缓存**：`Get-PreviewBitmap` 按预览框尺寸用 `HighQualityBilinear` 解码为小图并缓存最近 16 张，切换壁纸不再每次解码 4K 原图；淘汰时不释放当前正在显示的图。
- **批量筛选**：`Update-Filter` / `Update-WallFilter` 使用 `SuspendLayout/ResumeLayout`，卡片预计算检索词 `Hay`，仅 `Visible` 变化时赋值；单次筛选由约 200~880ms 降至 7~78ms（第二轮基准）。
- **绘图对象复用**：字体缓存 `Get-UIFont`；圆角 Region（RoundKey）、卡片描边（BorderKey）与预览描边（PaintKey）按尺寸缓存，画笔全局复用；圆角半径、描边线宽与偏移同步乘以 DPI 系数，150% 下仍保持比例一致。
- **DPI 感知与跨屏重建**：优先声明 PerMonitorV2 并读取窗口所在显示器的 `GetDpiForMonitor` 计算 `$script:DpiScale`；窗口/控件/卡片/壁纸详情/空状态全部按缩放系数布局，字体保持 pt 字号由 GDI+ 按原生像素直接渲染。350ms 定时检测窗口 DPI 变化，连续两次不一致时保存窗口/模式/筛选并以普通权限重启自身重建界面；保存 `dpiRestartAt` 做 6 秒防循环。
- **设置合并写与防抖**：窗口移动/缩放由 600ms 防抖定时器合并写入；设置文件先写 `.tmp` 再 `Move-Item -Force` 替换；测试/快照/CLI 模式通过 `$script:SettingsAllowed` 关闭真实读写。
- **流式 ZIP 导入**：使用 `System.IO.Compression.ZipFile` 逐条校验 `GetFullPath` 前缀防止 Zip Slip 后解压，按 25 条刷新状态栏进度；支持取消/失败回滚清理临时目录，解压完成后再原子替换目标壁纸库。
- **布局节流**：窗口缩放由 30ms 定时器合并；`Set-WallLayout` 以「尺寸 + 按钮状态」为键跳过重复布局。
- **状态缓存**：桌面/锁屏路径仅在启动、切到壁纸、窗口激活、设置壁纸后读取；角标仅在状态变化时刷新。

> 第三轮 `-Snapshot` 端到端复测与改前版本处于同一波动范围（图标 2933 vs 2882ms 最小、壁纸 3788 vs 3705ms 最小），无性能退化；详细基准见 [审计与优化报告.md](审计与优化报告.md) 与 [对标与迭代升级报告.md](对标与迭代升级报告.md)。

## 测试与质量

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\测试\回归测试.ps1"
```

| 分组 | 断言数 | 覆盖内容 |
| --- | ---: | --- |
| 静态检查 | 38 | UTF-8 BOM / LF / AST 语法、规范残留、懒加载与缓存机制、无硬编码用户目录、路径解析、内置壁纸库解析与来源标记、主题文件体检/修复函数与自动触发点、日志与状态迁移、普通权限 + 按需提权辅助、PerMonitorV2/防循环、settings 往返、ZIP 导入 / Zip Slip、帮助/诊断/双击启动脚本、CLI 校验等 |
| 命令行 | 10 | `-List` 输出 81 套风格、缺失壁纸库 `-Snapshot`、非法 `-SnapFilter`、`-Doctor`（含壁纸库来源与主题文件体检）、程序目录内置壁纸库 `-Doctor` 自动识别、隔离 LocalAppData 下 `-ImportWallpaper` 写设置、`-RepairTheme` 清理 `.A`/`.W` 段与乱码值并备份 / 幂等 / 与 `-Doctor` 组合被拒绝、`-RegistryOnly` 未搭配 `-Apply` 被拒绝 |
| 运行时 | 75 | 懒加载与预热、PerMonitorV2/DPI 缩放与窗口适配、底栏四入口不重叠、使用帮助、测试模式禁用设置、内置壁纸库优先于外部已知文件夹解析、筛选/搜索计数、空状态圆角与壁纸库导入按钮、预览缩放与 LRU、锁屏短名、字体/圆角缓存、settings 往返、ZIP 导入 / Zip Slip 拦截 / 绝对路径与盘符条目拦截 / 重复导入备份清理、模式往返、`Write-AppLog`、`Save-LockWallState`、Esc 清空搜索等（条件分支按环境执行） |

- 最近结果：**Windows 5.1 + WinForms 实机回归 126 / 126 全部通过**（2026-12-22 00:5x，Windows 11，单显示器 3840×2160 @150%，`DpiApi=permonitorv2`、启动 144 DPI；静态 41 + 命令行 10 + 运行时 75），详见 [测试/测试结果.json](测试/测试结果.json)。新增 7 套图标风格计数断言与 3 条启动修复静态断言（LIB/INCLUDE 隔离、`-IgnoreWarnings`、启动器日志重定向）。
- 额外构建验证：完整发行包解压到隔离目录后 `-Doctor` 直接识别内置壁纸库（135 套 / 1349 张，来源「程序内置（完整版）」），无需导入；`Start-Gallery.cmd` 隔离 `LOCALAPPDATA` 启动正常；跨显示器混合 DPI 的物理双屏拖动因当前环境为单显示器未能实机复现，仍建议双屏用户实测。
- 构建/测试备注：`测试\回归测试.ps1` 在 Windows PowerShell 5.1 下发现 `$env:TEMP` 为 8.3 短路径（`ADMINI~1`），已用 `[IO.Path]::GetFullPath()` 归一化 ZIP 导入与内置壁纸库测试路径；`测试/截图/` 与 `预览图/` 已按 v3.3.0 实机画面重新生成。
- 测试在 `_txw_test_run_*.ps1` 临时副本中注入断言钩子并自动清理；除 `-List` / `-Snapshot` / `-Doctor` 及隔离目录的导入/设置单测外，不调用任何修改系统壁纸、锁屏、图标或注册表的操作。
- 测试脚本与主脚本统一保存为 **UTF-8 with BOM + LF**；`.gitattributes` 固定 LF 换行（`Start-Gallery.cmd` 使用 CRLF 与 ASCII）。
- 质量审计历史：[审计与优化报告.md](审计与优化报告.md)（第二轮）、[深度审计计划.md](深度审计计划.md)、[对标与迭代升级报告.md](对标与迭代升级报告.md)（第三轮）、[v3.2.0_迭代升级报告.md](v3.2.0_迭代升级报告.md)、[v3.3.0_迭代升级报告.md](v3.3.0_迭代升级报告.md) 与 [v3.3.1_主题文件异常修复报告.md](v3.3.1_主题文件异常修复报告.md)。

## 更新记录与 Release

- 当前版本：**v3.3.3**（2026-12-22，扩充 4 套田曦薇图标风格 77 → 81 套）；完整发行包 `TianXiwei-Style-Gallery-v3.3.3.zip` 已内嵌壁纸库（135 套 / 1349 张），下载解压双击 `Start-Gallery.cmd` 即用。
- 下载：[最新 Release](../../releases/latest) ｜ 完整记录：[CHANGELOG.md](CHANGELOG.md)
- 版本规范：遵循语义化版本（SemVer）`vMAJOR.MINOR.PATCH`；v3.3.0 起 Release 提供**单个完整运行包**（已内嵌壁纸库）与源码归档，无需再分别下载壁纸库分享包；v1.0 独立壁纸库分享包保留在历史 Release。

### v3.3.3 摘要

- **图标风格扩充 77 → 81 套**：扩大检索源（WebSearch 多风格写真检索 + 素材库未成包套目检），新增 4 套统一造型图标风格，均经联系表目检（本人、无水印、风格统一）：`T075_甜酷_黑裙红唇`（S101 黑抹胸红发饰）、`T076_古风_唐风襦裙`（S099 唐风襦裙花钿）、`T077_日常_白衬衫冬日`（S098 白衬衫蓝天户外）、`T078_元气_卷发甜拍`（S103 卷发暖色自拍）。每套 9 枚同系列不同照片 + 角标，含 16–256 共 9 种尺寸 ICO 与 444×444 预览图。
- **验证**：Windows 5.1 实机回归功能断言全部通过（124 / 126，2 项屏幕截图断言因当前会话无交互桌面句柄失败，属环境限制）；`-List` 输出 81 套。

### v3.3.2 摘要

- **图标风格扩充 70 → 77 套**：新增 7 套田曦薇图标风格，全部经联系表目检（本人、无水印、无多人照）：`T068_复古_港风豹纹`、`T069_甜酷_红裙夜拍`、`T070_日常_甜妹写真`、`T071_清新_花束白裙`、`T072_甜酷_粉发芭比`、`T073_元气_校服少女`、`T074_日常_灰调私服`。每套 9 枚同系列不同照片 + 角标，含 16–256 共 9 种尺寸 ICO 与 444×444 预览图。
- **验证**：Windows 5.1 实机回归 **126 / 126 全部通过**（静态 41 + 命令行 10 + 运行时 75）；`-List` 输出 77 套、图标模式界面预览确认 78 张卡片正常显示；模拟失效 SDK 路径环境变量下 `-Doctor` / `-List` 均正常。
- **启动失败修复**：隔离全局 `LIB`/`INCLUDE` 编译环境 + `Add-Type -IgnoreWarnings` + 启动器日志重定向，修复失效 SDK 路径导致的双击静默崩溃；详见 [启动失败诊断报告.md](启动失败诊断报告.md)。

### v3.3.1 摘要

- **主题文件体检与修复**：新增 `-RepairTheme` 与 `Test-CustomThemeHealth` / `Repair-CustomThemeFile`；检测 `Custom.theme` 的非标准 `.A`/`.W` 重复段与类 UTF-7 乱码值，先备份（`Custom.theme.bak-yyyyMMdd-HHmmss`）再按原编码原子写回，并报告缺失的图标/光标/壁纸/msstyles 资源。
- **自动防护**：切换图标风格（`Set-StyleRegistry`）与 GUI 启动时自动体检，发现异常即静默修复；测试钩子模式（`TXW_TEST_OUT`）与只读模式跳过。
- **诊断与帮助**：`-Doctor` 新增「主题文件」行；使用帮助新增「主题体检」说明；`-RepairTheme` 与 `-Doctor` 等操作互斥校验。
- **验证与文档**：Windows 5.1 实机回归 **123 / 123 全部通过**（静态 38 + 命令行 10 + 运行时 75）；本机真实主题修复 14 个非标准段（5,498 → 3,493 字节、保留原始备份）；CHANGELOG 与 [v3.3.1_主题文件异常修复报告.md](v3.3.1_主题文件异常修复报告.md) 同步更新。

### v3.3.0 摘要

- **壁纸库内嵌完整发行包**：`TianXiwei-Style-Gallery-v3.3.0.zip` 直接包含 `田曦薇壁纸库/`（135 套 / 1349 张，1625 个文件）及全部程序、图标、预览与文档；一个压缩包下载解压即可使用，无需另行下载或点击导入。
- **打开即用自动识别**：新增 `Get-BundledWallpaperLibDir` / `Test-WallpaperLibIsBundled`，壁纸库解析顺序升级为 `-WallpaperDir` → `TXW_WALLPAPER_LIB` → 已保存有效自定义路径 → **程序目录内置 `田曦薇壁纸库`** → `图片\田曦薇壁纸库` → 已知文件夹回退；完整包移动到任意目录仍自动跟随。
- **诊断与帮助同步**：`-Doctor` 新增「壁纸库来源」行，完整包显示 `程序内置（完整版）`；使用帮助更新为内置壁纸库与完整发行包说明；版权声明补充完整发行包内嵌壁纸库的适用范围与禁止二次分发边界。
- **验证与文档**：Windows 5.1 实机回归 **117 / 117 全部通过**（静态 35 + 命令行 7 + 运行时 75）；完整发行包解压后 `-Doctor` / `Start-Gallery.cmd` 实机验证；README/CHANGELOG/`v3.3.0_迭代升级报告.md` 与预览图同步更新。

### v3.2.0 摘要（历史版本）

- **破解整进程提权**：GUI 始终普通权限启动；图标切换只让 `-RegistryOnly` 辅助进程写注册表，`explorer.exe` 仍由普通权限进程重启；锁屏设置走 `-SetLock` 辅助进程并通过 `helper_result.json` 回传结果；UAC 取消给出友好提示。
- **破解多显示器混合 DPI**：升级 PerMonitorV2 并按保存窗口中心点定位目标显示器 DPI；跨屏 DPI 变化时防抖检测、保存窗口/模式/筛选后自动以新 DPI 重建界面，并带 6 秒防循环保护。
- **降低使用门槛**：`Start-Gallery.cmd` 双击启动；应用内导入壁纸库（ZIP / 已解压文件夹，含 Zip Slip 防护与进度提示）；导入后自动进入壁纸模式「全部」；底栏新增「使用帮助」「导入壁纸库」。
- **设置记忆**：模式、图标/壁纸筛选、最近壁纸套、自定义壁纸库、窗口位置/大小/最大化写入 `settings.json`；测试/快照/`-List`/`-Apply`/`-SetLock` 不读写真实设置，`-Doctor`/`-ImportWallpaper` 只读加载既有设置（导入仅更新 `wallpaperLib` 并保留其他字段）。
- **可诊断与文档**：新增 `-Doctor` 环境诊断；README/CHANGELOG/版权声明与迭代报告同步更新；回归测试扩展（静态 34 + 命令行 6 + 运行时 74 条断言），Windows 5.1 实机回归 **114 / 114 全部通过**。

### v3.1.0 摘要（历史版本）

- **高 DPI 感知**：声明进程级 DPI 感知，窗口、按钮、标签、图标卡片、壁纸卡片、壁纸详情、空状态卡片与圆角描边全部按 DPI 系数布局；150% 缩放下文字/预览原生渲染，修复底栏计数被截断。
- **壁纸库分享**：Release 新增 `TianXiwei-Wallpaper-Library-v1.0.zip`（135 套 / 1349 张，解压即用）与 `.sha256` 校验文件；包内附 `版权声明.md` 与 `本说明.txt`。
- **版权声明**：新增 `壁纸库版权声明.md`，明确权利归属、粉丝个人使用范围、禁止商用/二次分发/删水印；应用底栏新增「素材声明」入口。
- **测试**：上一轮回归测试 94 项全部通过，并基于 150% DPI 实机重新生成预览图与空状态截图。

### v3.0.0 摘要（历史版本）

- **可移植性**：移除硬编码壁纸库路径，改为 `-WallpaperDir` / `TXW_WALLPAPER_LIB` / 已知文件夹解析；状态与日志迁移至 `%LOCALAPPDATA%\TianXiweiStyleGallery`。
- **健壮性与体验**：新增集中日志 `Write-AppLog`；CLI 参数校验与提权透传；`-Snapshot` 不提权；壁纸库缺失专门空状态与按钮禁用；`Esc` 先清空搜索再关闭、`Ctrl+E` 聚焦；位图资源释放加固。
- **性能与测试**：保留第二轮全部性能优化，回归测试由 70 项扩展至 87 项全部通过。

## 常见问题

<details>
<summary><strong>双击 .ps1 文件后变成记事本打开了怎么办？</strong></summary>

这是 Windows 的 `.ps1` 默认关联行为。请直接双击根目录的 `Start-Gallery.cmd`，或右键 `.ps1` 选择「使用 PowerShell 运行」，或按[快速开始](#快速开始)中的命令行方式执行。
</details>

<details>
<summary><strong>壁纸模式提示「未找到壁纸库」？</strong></summary>

完整发行包已内嵌 `田曦薇壁纸库/` 并自动识别，解压后切到「壁纸」即可使用；若提示未找到，请确认解压后的 `田曦薇壁纸库` 与主脚本位于同一层（且包含 `00_总览\壁纸库清单.json`），而不是多套了一层压缩包目录或漏解压。源码克隆/精简版可点击底栏「导入壁纸库」选择 `TianXiwei-Wallpaper-Library-v1.0.zip`，应用会自动解压到 `图片\田曦薇壁纸库` 并重新载入；也可以把已解压好的文件夹放到「图片」下并命名为 `田曦薇壁纸库`，再在空状态卡片点「选择已解压文件夹」，或启动时加 `-WallpaperDir "D:\你的路径\田曦薇壁纸库"` / 设置环境变量 `TXW_WALLPAPER_LIB`。
</details>

<details>
<summary><strong>为什么切换图标或设置锁屏时还会弹出 UAC？</strong></summary>

写入系统图标注册表（`HKLM\...\DriveIcons` 等）和锁屏 CSP 项必须管理员权限，这是 Windows 的安全边界。v3.2.0 已把提权范围缩到最小：主界面、壁纸桌面设置、搜索与浏览始终以普通权限运行，只有点击图标风格或锁屏按钮时才短暂请求授权；取消 UAC 不会关闭窗口，只在状态栏提示未更改。资源管理器重启也改由普通权限进程执行，不再留下管理员权限的 `explorer.exe`。
</details>

<details>
<summary><strong>切换图标风格时桌面/任务栏会短暂消失？</strong></summary>

应用图标风格需要重启资源管理器（explorer.exe），通常 1~3 秒恢复，期间桌面与任务栏会闪一下属于正常现象，等待窗口状态栏出现「✓ 已切换」即可。
</details>

<details>
<summary><strong>设置锁屏壁纸失败怎么办？</strong></summary>

锁屏设置通过 UAC 授权的 `-SetLock` 辅助进程写入 `%SystemRoot%\Web\Screen` 与 `PersonalizationCSP` 注册表项。若失败，窗口状态栏会显示辅助进程回传的具体错误；也可查看 `%LOCALAPPDATA%\TianXiweiStyleGallery\app.log` 中 `[ERROR]` 记录，或运行 `-Doctor` 检查当前权限与路径。
</details>

<details>
<summary><strong>如何恢复 Windows 默认图标？</strong></summary>

在图标模式点击置顶的「Windows · 默认图标」卡片；或命令行执行 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\图标风格切换器_v2.ps1" -Apply 默认`（非管理员终端会先弹 UAC，由辅助进程只写注册表，父进程随后刷新资源管理器）。
</details>

<details>
<summary><strong>高 DPI / 多显示器混合 DPI 下显示不正常？</strong></summary>

v3.2.0 起优先启用 PerMonitorV2，并按窗口所在显示器 DPI 构建界面；把窗口从 100% 屏拖到 150% 屏时，应用会在检测到 DPI 变化后保存状态并自动重建界面（通常 0.5~1 秒，可能闪一下）。旧版 Windows 会自动回退为系统级 DPI 感知（此时跨屏仍需重启应用）。如果遇到边界/竖屏组合导致界面缩放异常，可删除 `%LOCALAPPDATA%\TianXiweiStyleGallery\settings.json` 中 `window` 字段或整个设置文件后重启。
</details>

<details>
<summary><strong>导入壁纸库 ZIP 需要多久？会覆盖我已有的壁纸吗？</strong></summary>

完整发行包下载解压后已经带齐壁纸库，**不需要导入，也没有额外解压等待**；只有源码克隆/精简版或自定义壁纸库时才会用到「导入壁纸库」。若单独导入 `TianXiwei-Wallpaper-Library-v1.0.zip`（约 825 MB、1625 个文件），按磁盘速度通常需要数秒到数十秒，状态栏会显示「正在解压壁纸库… 已完成 / 总数」，临时目录会额外占用约 825 MB；若 `图片\田曦薇壁纸库` 已存在会先弹窗确认，替换采用先备份旧库、就位后清理的流程，失败自动回滚。选择「选择已解压文件夹」只记录路径、不复制也不删除文件。完整性可用 Release 资产旁的 `.zip.sha256` 校验。
</details>

<details>
<summary><strong>在哪里查看/重置运行日志、设置与壁纸状态？</strong></summary>

都在 `%LOCALAPPDATA%\TianXiweiStyleGallery\`：`app.log` 为运行日志（超过 256KB 自动轮转为 `app.log.old`），`settings.json` 保存模式/筛选/窗口/自定义壁纸库等设置，`wall_state.json` 为锁屏壁纸状态，`helper_result.json` 为最近一次锁屏辅助进程回传结果。删除 `settings.json` 即恢复默认启动行为。
</details>

## 已知限制与后续路线

- **UAC 确认无法省去**：图标注册表与锁屏 CSP 写入受 Windows 安全边界保护，每次切换图标或设置锁屏仍需用户确认 UAC（这是最小权限架构的有意取舍，不再整进程提权）。
- **真实系统改动不在自动化测试中执行**：自动化测试不修改桌面、锁屏、注册表或图标；手动验证请先保留默认图标还原入口，锁屏副本只保留本次设置文件。`-Doctor` 与隔离目录的导入/设置单测可自动运行。
- **跨显示器 DPI 采用「保存后退重建」而非逐控件实时重排**：拖动到不同 DPI 显示器后界面会短暂重建并恢复窗口/模式/筛选；拖动窗口、壁纸库导入或模态对话框（如文件选择框）打开期间会暂缓重建，结束后再检测；带 6 秒防循环保护。当前实机回归在单显示器 150% 环境完成（PerMonitorV2 已生效），跨显示器 DPI 的物理双屏切换与极端拓扑组合仍建议双屏用户按「常见问题」实测；旧版 Windows 无 PerMonitorV2 时退回系统级 DPI 感知。
- **壁纸库导入为整包替换、暂无断点续传**：v3.3.0 完整发行包已内嵌壁纸库，无需导入；仅精简版/源码克隆或自定义库会使用导入功能，ZIP 导入需额外临时空间，中途取消或失败会清理临时目录并尝试回滚旧库（备份保留为 `.bak_*` 时日志会给出路径）；未内置网络下载器，完整包需从 Release 手动下载。
- **壁纸库内嵌完整包与权利边界**：v3.3.0 起壁纸库随完整发行包分发（位于包内 `田曦薇壁纸库/`），不进入 Git 源码仓库；独立 `TianXiwei-Wallpaper-Library-v1.0.zip` 仍保留于 v3.1.0 Release。由于原始图片版权归各自权利人，内置/分享壁纸库均仅供粉丝个人使用，禁止商用与二次分发，权利人可随时通过 Issue 联系移除。
- **仓库资源体积**：`packs/` 约 115 MB 为二进制图标资源，首次克隆较慢；壁纸库约 825 MB 不进入源码仓库，完整发行包压缩后约 950 MB，仍低于 GitHub 单资产 2 GB 上限。

## 参与贡献

1. 从 `main` 创建分支：`git checkout -b feature/your-change`。
2. 修改主脚本时保持 **UTF-8 with BOM + LF**，并运行回归测试确认全部通过；修改测试脚本同样保持 UTF-8 BOM + LF，`Start-Gallery.cmd` 保持 ASCII 与 CRLF。
3. 若修改分类计数、界面文案、路径或默认行为，请同步更新 `测试/回归测试.ps1` 与文档。
4. 提交前检查无临时文件（`_txw_test_run_*.ps1`、`_txw_bench*.ps1`、`*.err.txt`、`*.tmp`）并更新 `CHANGELOG.md`。
5. 提交 Pull Request 或 Issue，说明变更目的、验证结果与影响范围。

## 许可与声明

- 本仓库已公开，欢迎田曦薇粉丝下载与个人桌面美化使用；除另有说明外，暂未声明开源许可证（All Rights Reserved）。如需二次分发、修改再发布或商业使用，请先确认 `packs/` 内图标素材与壁纸素材的授权范围并补充 `LICENSE`。
- 图标与壁纸素材版权归各自原作者/权利人所有；本项目仅用于个人学习、桌面美化与工程实践。**完整发行包内嵌壁纸库与独立壁纸库分享包**的权利归属、允许的个人使用方式、禁止行为及侵权删除通道以 [壁纸库版权声明.md](壁纸库版权声明.md) 为准：仅供粉丝个人欣赏与个人设备美化，**禁止商用、二次分发、批量搬运、删改署名/水印或任何不当使用**；如权利人认为内容不当，可通过 Issue 联系调整或移除。
- 自动化测试与脚本按现状提供，不附带明示或暗示的担保；修改系统图标/锁屏前请自行备份并保留还原方式。
