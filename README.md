<div align="center">
  <img src="ui_icons/app.png" width="104" alt="田曦薇 · 风格馆图标" />
  <h1>田曦薇 · 风格馆</h1>
  <p><strong>Windows 桌面图标风格与壁纸切换器</strong><br/>
  单文件 PowerShell + WinForms · 免安装 · 一键还原默认图标 · 本地优先</p>
  <p>
    <img src="https://img.shields.io/badge/Platform-Windows%2010%20%7C%2011-0078D6?style=flat-square&logo=windows11&logoColor=white" alt="Platform: Windows 10 | 11" />
    <img src="https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat-square&logo=powershell&logoColor=white" alt="PowerShell 5.1" />
    <img src="https://img.shields.io/badge/Tests-94%20passed-brightgreen?style=flat-square" alt="Tests: 94 passed" />
    <a href="../../releases/tag/v3.1.0"><img src="https://img.shields.io/badge/Release-v3.1.0-blue?style=flat-square" alt="Release: v3.1.0" /></a>
  </p>
  <p>
    <a href="../../releases/latest"><strong>下载最新 Release</strong></a> ·
    <a href="#快速开始">快速开始</a> ·
    <a href="#功能特性">功能特性</a> ·
    <a href="#命令行与配置">命令行</a> ·
    <a href="#测试与质量">测试与质量</a>
  </p>
</div>

> 面向 Windows 10/11 的桌面美化工具：在 **70 套图标风格**与 **135 套壁纸（1349 张）**之间快速切换，支持即时搜索、桌面/锁屏壁纸设置与一键恢复系统默认图标。进程级高 DPI 感知，资源全部本地读取，不覆盖系统图标文件、不联网。

---

## 预览

| 图标模式 | 壁纸模式 · 全部 | 壁纸模式 · 竖屏手机 |
| :---: | :---: | :---: |
| <img src="预览图/界面预览_图标模式.png" width="360" alt="图标模式界面预览" /> | <img src="预览图/界面预览_壁纸模式.png" width="360" alt="壁纸模式（全部）界面预览" /> | <img src="预览图/界面预览_壁纸模式_手机.png" width="360" alt="壁纸模式（竖屏手机）界面预览" /> |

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

1. 打开 [Releases](../../releases/latest)，下载最新 `TianXiwei-Style-Gallery-vX.Y.Z.zip`（当前 `v3.1.0`）。
2. 解压到任意可写目录（例如 `D:\Tools\TianXiweiStyleGallery`）。
3. 右键 `图标风格切换器_v2.ps1` → **使用 PowerShell 运行**；或在终端执行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\图标风格切换器_v2.ps1"
```

4. 首次弹出 UAC 提权窗口时选择「是」。默认进入图标模式，点击顶部「壁纸」即可切换。

> **壁纸库分享包（可选下载）**：从 [最新 Release](../../releases/latest) 下载 `TianXiwei-Wallpaper-Library-v1.0.zip`（约 825 MB，135 套 / 1349 张），解压到 Windows「图片」文件夹即可得到 `图片\田曦薇壁纸库`；也可用 `-WallpaperDir <目录>` / 环境变量 `TXW_WALLPAPER_LIB` 指定已有壁纸库。没有壁纸库时图标模式不受影响，壁纸模式会显示「未找到壁纸库」空状态。
>
> **版权提示**：壁纸库仅供粉丝个人欣赏与个人桌面美化使用，**严禁商用、二次分发或冒充原创**；素材版权归田曦薇女士、摄影师、工作室及原发布平台等权利人所有。下载即表示已阅读并同意 [壁纸库版权声明.md](壁纸库版权声明.md)。

### 方式二：从仓库克隆

仓库已公开，可直接通过 HTTPS 克隆（无需配置 SSH Key）：

```powershell
git clone https://github.com/Jinny168/vivian-tian-xiwei-style-gallery.git
cd vivian-tian-xiwei-style-gallery
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\图标风格切换器_v2.ps1"
```

### 环境要求

| 项目 | 要求 |
| --- | --- |
| 操作系统 | Windows 10 / 11（x64） |
| 运行时 | Windows PowerShell 5.1（系统自带 `powershell.exe`） |
| 权限 | 切换图标风格与设置锁屏壁纸需要管理员权限（启动时通过 UAC 提权） |
| 第三方依赖 | 无；无需安装 PowerShell 模块、.NET SDK 或外部程序 |
| 磁盘空间 | 程序与图标包约 115 MB；壁纸库分享包解压后约 825 MB（另计） |
| 显示分辨率 | 建议 1280×720 及以上（逻辑窗口最小 1120×720，按系统 DPI 等比缩放） |

> 请使用 `powershell.exe`（5.1）而不是 PowerShell 7（`pwsh`）启动；`-Snapshot` 只读预览模式不会触发提权，可在普通权限下使用。

## 功能特性

| 能力 | 说明 |
| --- | --- |
| 70 套图标风格 | 覆盖古风、新中式、杂志、复古、甜酷、清冷、元气、梦幻、红毯、日常 10 个分类；每套包含预览图与 9 类系统图标（回收站空/满、此电脑、用户文件、网络、控制面板、文件夹、C/D/E 盘） |
| 一键还原默认 | 置顶「Windows · 默认图标」卡片，随时恢复系统原版 `imageres.dll` 图标，不覆盖系统文件 |
| 135 套壁纸 / 1349 张 | 支持全部、横屏电脑、竖屏手机、全部高清、旧版精选 5 个分类标签，张数实时统计 |
| 桌面 + 锁屏完整链路 | 支持设为桌面壁纸、设为锁屏壁纸、同时设为桌面和锁屏；锁屏副本通过 `TxwLock_*.jpg` + `PersonalizationCSP` 设置 |
| 即时搜索与筛选 | 搜索框输入即筛选（匹配标题、分类、标签）；卡片空状态为白色圆角提示卡；`Ctrl+F` / `Ctrl+E` 聚焦，`Esc` 先清空搜索再关闭窗口 |
| 随机切换 | 「随机」按钮或 `F5`：图标模式随机应用一套风格；壁纸模式按当前分类目标随机（手机类 → 锁屏，其余 → 桌面） |
| 单张浏览 | 壁纸预览区上一张/下一张（支持 `←` / `→`），单图套自动禁用翻页按钮 |
| 进程级高 DPI 感知 | 启动时声明 `SetProcessDPIAware`，按系统 DPI 统一缩放窗口、控件、卡片、圆角与描边；在 150% 缩放下文字与图片按原生像素渲染，不再被位图拉伸 |
| 素材声明入口 | 底栏常驻「素材声明」可点击文字，一键打开 `壁纸库版权声明.md`；壁纸库分享包内附独立版权声明与安装说明 |
| 可移植与可诊断 | 壁纸库走已知文件夹/环境变量/参数；状态与日志写入 `%LOCALAPPDATA%\TianXiweiStyleGallery`；关键失败路径写日志并 256KB 轮转 |
| 自动化回归 | 94 项断言（静态 26 + 命令行 3 + 运行时 65）覆盖核心交互、DPI 缩放、缓存、空状态、路径解析与容错 |

## 使用指南

### 模式与快捷键

| 操作 | 快捷键 / 入口 | 说明 |
| --- | --- | --- |
| 切换图标 / 壁纸模式 | 顶部「图标」/「壁纸」分段按钮 | 按需懒加载；图标模式下会空闲分片预热壁纸卡片 |
| 聚焦搜索框 | `Ctrl+F` 或 `Ctrl+E` | 占位文字「搜索图标 / 壁纸…」；启动时不抢占焦点 |
| 清空搜索 / 关闭窗口 | `Esc` | 搜索框聚焦且有内容时先清空并恢复列表；再按一次或空搜索时关闭窗口；也可点搜索框右侧 `×` |
| 随机切换 | `F5` 或右上角「随机」 | 按当前模式与壁纸分类执行 |
| 壁纸翻页 | `←` / `→` 或预览区「上一张」「下一张」 | 仅壁纸模式；到达首尾自动循环 |
| 打开壁纸库 / 图标包目录 | 右上角「壁纸库」/「图标包」 | 壁纸库缺失时在状态栏给出放置/指定目录提示 |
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
- 壁纸库缺失或清单不存在时：状态栏计数显示「壁纸库未找到」、左侧显示「未找到壁纸库」空状态卡片、右侧操作按钮禁用。

### 壁纸库约定

- 默认位置：Windows「图片」已知文件夹下的 `田曦薇壁纸库`（本机即 `C:\Users\Administrator\Pictures\田曦薇壁纸库`）。
- 覆盖顺序：`-WallpaperDir` → 环境变量 `TXW_WALLPAPER_LIB` → `图片\田曦薇壁纸库`（存在清单时） → `%USERPROFILE%\Pictures\田曦薇壁纸库`（存在清单时） → `图片\田曦薇壁纸库` → 脚本目录 `田曦薇壁纸库`。
- 清单文件：`00_总览\壁纸库清单.json`；程序同时读取 `00_总览\covers\`、`00_总览\thumbs\` 下的封面与缩略图。
- 分类图片目录（`横屏电脑壁纸\`、`竖屏手机壁纸\` 及 `01_…`～`12_…` 目录）由清单 `Dir` 字段直接引用，**不要改名或移动**。

## 命令行与配置

### 启动参数

| 参数 | 取值 | 说明 | 示例 |
| --- | --- | --- | --- |
| `-SnapMode` | `icons` / `wall` | 启动时进入的模式，默认 `icons` | `-SnapMode wall` |
| `-SnapFilter` | `ALL` / `D` / `P` / `HD` / `L` | 启动时选中的壁纸分类（配合壁纸模式或快照） | `-SnapMode wall -SnapFilter P` |
| `-SnapSet` | 壁纸套 ID（如 `D001`） | 启动时预选指定壁纸套 | `-SnapMode wall -SnapSet D001` |
| `-List` | — | 列出 70 套可用图标风格并退出 | `-List` |
| `-Apply` | 风格 ID / 名称 / `default` / `默认` | 命令行切换图标风格，执行后退出；`default` 还原 Windows 默认图标 | `-Apply 默认` |
| `-Snapshot` | PNG 路径 | 导出界面预览图（只读、不提权，开发与文档用） | `-Snapshot .\preview.png -SnapMode wall` |
| `-WallpaperDir` | 目录路径 | 指定壁纸库目录，覆盖默认已知文件夹 | `-WallpaperDir D:\Wallpapers\田曦薇壁纸库` |

- 环境变量 `TXW_WALLPAPER_LIB` 可作为 `-WallpaperDir` 的替代（参数优先级更高）。
- 常规 GUI 启动与 `-Apply` 在需要时通过 UAC 提权并完整透传参数；`-Snapshot` 不触发提权。
- 启动前会校验危险/非法参数：`-Apply` 含引号或换行、`-SnapMode` 非 `icons|wall`、`-SnapFilter` 非枚举值、`-SnapSet` 含非法字符等会直接报错退出，避免命令行拼接风险。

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
```

### 数据与日志位置

| 数据 | 位置 | 说明 |
| --- | --- | --- |
| 壁纸库 | `图片\田曦薇壁纸库`（或 `-WallpaperDir` / `TXW_WALLPAPER_LIB`） | 只读资源，不随程序移动；可下载 Release 分享包并解压到「图片」 |
| 版权声明 | `壁纸库版权声明.md`（与主脚本同目录） | 壁纸库权利归属、允许的个人使用方式、禁止行为与删除通道；底栏「素材声明」可直接打开 |
| 壁纸状态 | `%LOCALAPPDATA%\TianXiweiStyleGallery\wall_state.json` | 记录最近一次锁屏来源；首次启动兼容读取旧版脚本目录 `wall_state.json` |
| 运行日志 | `%LOCALAPPDATA%\TianXiweiStyleGallery\app.log` | 带时间戳与级别；超过 256KB 轮转为 `app.log.old` |
| 图标风格清单 | `themes_v2.json` | 70 套风格 ID、名称、分类、预览图相对路径 |
| 图标包 | `packs\<ID>\` | 每套预览图 + 9 个 `.ico` 图标文件 |

## 项目结构

```text
IconStyles/
├─ 图标风格切换器_v2.ps1     # 主程序（单文件 PowerShell 5.1 + WinForms）
├─ themes_v2.json            # 70 套图标风格清单
├─ packs/                    # 图标包资源（70 套 × 预览图与图标）
├─ ui_icons/                 # app.ico / app.png / search.png
├─ default_preview.png       # 「Windows · 默认图标」卡片预览
├─ 预览图/                    # 界面预览图（由 -Snapshot 生成）
├─ 测试/                      # 回归测试.ps1、测试结果.json、截图/
├─ README.md
├─ CHANGELOG.md              # 版本更新记录（Keep a Changelog 风格）
├─ 壁纸库版权声明.md          # 壁纸库分享包与壁纸素材的版权/个人使用声明
├─ v3.1.0_迭代升级报告.md      # 本轮高 DPI 适配、壁纸库分享与测试记录
├─ 审计与优化报告.md          # 第二轮：前后端审计与性能基准
├─ 深度审计计划.md            # 第三轮：历史回顾、审计范围与出口标准
├─ 对标与迭代升级报告.md      # 第三轮：互联网对标、深度审计发现与升级记录
├─ .gitignore / .gitattributes
└─ 归档/                      # 旧版 v1、旧图标/旧预览、停用 HTML、各轮脚本备份
```

> 归档目录仅保留历史回溯用途；日常运行只需要主脚本、`themes_v2.json`、`packs/`、`ui_icons/`、`default_preview.png`。

## 设计理念与性能

### 设计原则

- **零安装、单文件**：主程序只有一个 `.ps1`，依赖系统自带 PowerShell 5.1 与 WinForms，下载解压即用。
- **不覆盖系统文件**：图标包存放于 `packs/`，通过当前用户/本机图标注册表指向外置 `.ico`；默认卡片可一键还原。
- **本地优先、可移植**：壁纸与图标资源全部本地读取；壁纸库与状态/日志位置可配置或迁移，不在程序目录写入个人数据。
- **失败可诊断**：关键成功/失败路径写入集中日志，避免依赖静默 `catch`；改前快照与测试结果可追溯。

### 性能优化

- **按需懒加载 + 空闲预热**：启动只构建当前模式的卡片；图标模式下 `WallWarmTimer` 每 100ms 分片建 8 张壁纸卡片（约 1.8s 完成），首次点「壁纸」不再一次性卡顿。
- **预览缩放 + LRU 缓存**：`Get-PreviewBitmap` 按预览框尺寸用 `HighQualityBilinear` 解码为小图并缓存最近 16 张，切换壁纸不再每次解码 4K 原图；淘汰时不释放当前正在显示的图。
- **批量筛选**：`Update-Filter` / `Update-WallFilter` 使用 `SuspendLayout/ResumeLayout`，卡片预计算检索词 `Hay`，仅 `Visible` 变化时赋值；单次筛选由约 200~880ms 降至 7~78ms（第二轮基准）。
- **绘图对象复用**：字体缓存 `Get-UIFont`；圆角 Region（RoundKey）、卡片描边（BorderKey）与预览描边（PaintKey）按尺寸缓存，画笔全局复用；圆角半径、描边线宽与偏移同步乘以 DPI 系数，150% 下仍保持比例一致。
- **DPI 感知**：声明进程级 DPI 感知并按 `DpiX / 96` 计算 `$script:DpiScale`，窗口/控件/卡片/壁纸详情/空状态全部按缩放系数布局；字体保持 pt 字号由 GDI+ 按原生像素直接渲染，避免系统位图拉伸造成的模糊。
- **布局节流**：窗口缩放由 30ms 定时器合并；`Set-WallLayout` 以「尺寸 + 按钮状态」为键跳过重复布局。
- **状态缓存**：桌面/锁屏路径仅在启动、切到壁纸、窗口激活、设置壁纸后读取；角标仅在状态变化时刷新。

> 第三轮 `-Snapshot` 端到端复测与改前版本处于同一波动范围（图标 2933 vs 2882ms 最小、壁纸 3788 vs 3705ms 最小），无性能退化；详细基准见 [审计与优化报告.md](审计与优化报告.md) 与 [对标与迭代升级报告.md](对标与迭代升级报告.md)。

## 测试与质量

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File ".\测试\回归测试.ps1"
```

| 分组 | 断言数 | 覆盖内容 |
| --- | ---: | --- |
| 静态检查 | 26 | UTF-8 BOM / LF / AST 语法、规范残留、懒加载与缓存机制、无硬编码用户目录、路径解析、日志与状态迁移、CLI 校验与透传、资源释放、DPI 缩放辅助函数与素材声明入口等 |
| 命令行 | 3 | `-List` 输出 70 套风格、缺失壁纸库 `-Snapshot`、非法 `-SnapFilter` 拒绝启动 |
| 运行时 | 65 | 卡片懒加载与预热、DPI 缩放/窗口适配、筛选/搜索计数、空状态卡片、预览缩放与 LRU、锁屏短名、字体/圆角缓存、素材声明与计数不重叠、模式往返、`Write-AppLog`、`Save-LockWallState`、Esc 清空搜索等 |

- 最近结果：**94 项通过 / 0 失败**（在 150% DPI 的 3840×2160 环境实测），详见 [测试/测试结果.json](测试/测试结果.json)。
- 测试在 `_txw_test_run_*.ps1` 临时副本中注入断言钩子并自动清理；除 `-List` / `-Snapshot` / 非法参数外不调用任何修改系统壁纸、锁屏、图标或注册表的操作。
- 测试脚本与主脚本统一保存为 **UTF-8 with BOM + LF**；`.gitattributes` 固定 LF 换行。
- 质量审计历史：[审计与优化报告.md](审计与优化报告.md)（第二轮）、[深度审计计划.md](深度审计计划.md) 与 [对标与迭代升级报告.md](对标与迭代升级报告.md)（第三轮）。

## 更新记录与 Release

- 当前版本：**v3.1.0**（2026-12-20，高 DPI 适配 + 壁纸库分享包 + 版权声明）
- 下载：[最新 Release](../../releases/latest) ｜ 完整记录：[CHANGELOG.md](CHANGELOG.md)
- 版本规范：遵循语义化版本（SemVer）`vMAJOR.MINOR.PATCH`；每个 Release 提供应用运行包、壁纸库分享包（独立资源版本 `v1.0`）与源码归档。

### v3.1.0 摘要

- **高 DPI 感知**：声明进程级 DPI 感知，窗口、按钮、标签、图标卡片、壁纸卡片、壁纸详情、空状态卡片与圆角描边全部按 DPI 系数布局；150% 缩放下文字/预览原生渲染，修复底栏计数被截断。
- **壁纸库分享**：Release 新增 `TianXiwei-Wallpaper-Library-v1.0.zip`（135 套 / 1349 张，解压即用）与 `.sha256` 校验文件；包内附 `版权声明.md` 与 `本说明.txt`。
- **版权声明**：新增 `壁纸库版权声明.md`，明确权利归属、粉丝个人使用范围、禁止商用/二次分发/删水印；应用底栏新增「素材声明」入口。
- **测试**：回归测试扩展至 **94 项全部通过**，并基于 150% DPI 实机重新生成预览图与空状态截图。

### v3.0.0 摘要（历史版本）

- **可移植性**：移除硬编码壁纸库路径，改为 `-WallpaperDir` / `TXW_WALLPAPER_LIB` / 已知文件夹解析；状态与日志迁移至 `%LOCALAPPDATA%\TianXiweiStyleGallery`。
- **健壮性与体验**：新增集中日志 `Write-AppLog`；CLI 参数校验与提权透传；`-Snapshot` 不提权；壁纸库缺失专门空状态与按钮禁用；`Esc` 先清空搜索再关闭、`Ctrl+E` 聚焦；位图资源释放加固。
- **性能与测试**：保留第二轮全部性能优化，回归测试由 70 项扩展至 87 项全部通过。

## 常见问题

<details>
<summary><strong>双击 .ps1 文件后变成记事本打开了怎么办？</strong></summary>

这是 Windows 的 `.ps1` 默认关联行为。请右键文件选择「使用 PowerShell 运行」，或按[快速开始](#快速开始)中的命令行方式执行。
</details>

<details>
<summary><strong>壁纸模式提示「未找到壁纸库」？</strong></summary>

将壁纸库文件夹放到「图片」目录下并命名为 `田曦薇壁纸库`（确保其中存在 `00_总览\壁纸库清单.json`），或启动时加 `-WallpaperDir "D:\你的路径\田曦薇壁纸库"`，或设置环境变量 `TXW_WALLPAPER_LIB`。
</details>

<details>
<summary><strong>切换图标风格时桌面/任务栏会短暂消失？</strong></summary>

应用图标风格需要重启资源管理器（explorer.exe），通常 1~3 秒恢复，期间桌面与任务栏会闪一下属于正常现象，等待窗口状态栏出现「✓ 已切换」即可。
</details>

<details>
<summary><strong>设置锁屏壁纸失败怎么办？</strong></summary>

锁屏设置需要管理员权限，并需要写入 `%SystemRoot%\Web\Screen` 与 `PersonalizationCSP` 注册表项。请确认应用已通过 UAC 提权启动，并查看 `%LOCALAPPDATA%\TianXiweiStyleGallery\app.log` 中 `[ERROR]` 记录。
</details>

<details>
<summary><strong>如何恢复 Windows 默认图标？</strong></summary>

在图标模式点击置顶的「Windows · 默认图标」卡片；或命令行执行 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\图标风格切换器_v2.ps1" -Apply 默认`。
</details>

<details>
<summary><strong>高 DPI / 150% 缩放下文字是否清晰？如何下载壁纸库？</strong></summary>

v3.1.0 起已声明进程级高 DPI 感知并按系统 DPI 等比缩放布局（100% / 125% / 150% / 200% 均由 Windows 提供缩放系数），文字与图片按原生像素渲染，不再是位图拉伸。壁纸库可在 [最新 Release](../../releases/latest) 下载 `TianXiwei-Wallpaper-Library-v1.0.zip`，解压到「图片」文件夹即可；详细安装步骤见包内 `本说明.txt`，使用边界见 [壁纸库版权声明.md](壁纸库版权声明.md)。
</details>

<details>
<summary><strong>在哪里查看运行日志和壁纸状态？</strong></summary>

都在 `%LOCALAPPDATA%\TianXiweiStyleGallery\`：`app.log` 为运行日志（超过 256KB 自动轮转为 `app.log.old`），`wall_state.json` 为锁屏壁纸状态。
</details>

## 已知限制与后续路线

- **整进程提权**：当前 UI 与注册表写入同进程管理员运行；后续可拆分为最小权限辅助进程（仅写入/设置动作提权），降低 UI 进程权限面。本轮聚焦高 DPI 与壁纸库分享，此项保留为后续独立迭代。
- **真实系统改动不在自动化测试中执行**：自动化测试不修改桌面、锁屏、注册表或图标；手动验证请先保留默认图标还原入口，锁屏副本只保留本次设置文件。
- **壁纸库分享包与权利边界**：壁纸库以独立 Release 资源 `TianXiwei-Wallpaper-Library-v1.0.zip` 提供，不进入源码仓库；由于原始图片版权归各自权利人，分享包仅供粉丝个人使用，禁止商用与二次分发，权利人可随时通过 Issue 联系移除。
- **仓库资源体积**：`packs/` 约 115 MB 为二进制图标资源，首次克隆较慢；后续可评估 Git LFS 或分离发布包（壁纸库已采用独立 Release 资产降低仓库体积）。

## 参与贡献

1. 从 `main` 创建分支：`git checkout -b feature/your-change`。
2. 修改主脚本时保持 **UTF-8 with BOM + LF**，并运行回归测试确认 94 项全部通过。
3. 若修改分类计数、界面文案、路径或默认行为，请同步更新 `测试/回归测试.ps1` 与文档。
4. 提交前检查无临时文件（`_txw_test_run_*.ps1`、`_txw_bench*.ps1`、`*.err.txt`）并更新 `CHANGELOG.md`。
5. 提交 Pull Request 或 Issue，说明变更目的、验证结果与影响范围。

## 许可与声明

- 本仓库已公开，欢迎田曦薇粉丝下载与个人桌面美化使用；除另有说明外，暂未声明开源许可证（All Rights Reserved）。如需二次分发、修改再发布或商业使用，请先确认 `packs/` 内图标素材与壁纸素材的授权范围并补充 `LICENSE`。
- 图标与壁纸素材版权归各自原作者/权利人所有；本项目仅用于个人学习、桌面美化与工程实践。**壁纸库分享包**的权利归属、允许的个人使用方式、禁止行为及侵权删除通道以 [壁纸库版权声明.md](壁纸库版权声明.md) 为准：仅供粉丝个人欣赏与个人设备美化，**禁止商用、二次分发、批量搬运、删改署名/水印或任何不当使用**；如权利人认为内容不当，可通过 Issue 联系调整或移除。
- 自动化测试与脚本按现状提供，不附带明示或暗示的担保；修改系统图标/锁屏前请自行备份并保留还原方式。