# Rime EZ Setup · 渐进云候选实验版

面向 Windows 小狼毫的雾凇拼音懒人包，整合模糊音、万象简体语法模型和可选云联想。

仓库采用轻量配置方式。方案、词库、OpenCC 数据和配套 Lua 在安装时从雾凇拼音的固定 commit 下载，万象模型单独下载并校验 SHA-256。本仓库保存自定义补丁、云联想适配、Windows 安装与验收脚本，以及上游版本和许可证信息。

## 功能

- 使用雾凇全拼 `rime_ice`，默认简体，保留简繁切换。
- 启用 `n/l`、`en/eng`、`in/ing` 双向模糊音。
- 显示 `nü/lü`、`nüe/lüe` 形式的拼音预编辑文本。
- 加载万象简体 LTS 语法模型。
- 使用雪见简洁版，浅色和深色模式均为白底、深蓝首选、灰色数字序号。候选横排，行内预编辑，圆角无阴影。
- 通过方案菜单切换云联想，并保存开关状态。
- 保留本地第一个候选，将首个与它不同的候选放在第二位，再对后续重复候选去重。
- 安装前备份现有 Rime 用户目录，安装失败时尝试恢复文件。

## 环境要求

- Windows，以及已安装的小狼毫。本包围绕小狼毫 0.18.0 配置，其他版本需要自行验证。
- Windows PowerShell 5.1 或兼容的 PowerShell 环境。
- 使用 Git 下载本仓库时需要 Git。
- Windows x64 发布包自带 Go 云联想后台，用户无需安装 Python 或 Go。源码安装云联想需 Go 1.25+ 编译，或直接使用发布包。
- 安装时能访问 GitHub 的源码与 Release 下载地址。启用云联想后还需要访问云联想服务。

## 快速安装

**下载一键包后，完整解压到本地目录，双击 `install.cmd`。** 请将解压目录放在 Rime 用户目录之外。已有用户请先留意下方同名配置覆盖范围。安装完成后按任意键关闭窗口。

### 从源码安装

在 Windows PowerShell 中执行。

```powershell
git clone https://github.com/javilak/rime-ezsetup.git
Set-Location rime-ezsetup
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1
```

已配置 GitHub SSH 的用户，也可以通过 SSH 下载。

```powershell
git clone git@github.com:javilak/rime-ezsetup.git
Set-Location rime-ezsetup
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1
```

也可在 GitHub 仓库页面选择 **Code → Download ZIP**，解压后双击 `install.cmd`。

### 安装会执行什么

脚本默认将 `%APPDATA%\Rime` 作为用户目录。脚本先下载并校验雾凇压缩包与万象模型，再退出小狼毫，把用户数据备份到同级的 Rime-backup-时间戳 目录，最后写入配置。

升级时会核对旧任务是否指向当前用户目录的 Python 脚本或 Go 程序，等待旧后台退出，再将登录任务切换到常驻的 wenyun_worker.exe。旧 Python 文件保留供回退。新后台启动后会通过本地管道核对进程 ID 和程序 SHA-256。云联想后台通过登录任务 `RimeWenyunWorker` 启动。最后调用 `WeaselDeployer.exe /deploy` 并启动小狼毫服务。

安装保留已有的 `custom_phrase.txt`，覆盖同名方案文件、词库，以及 `default.custom.yaml`、`rime_ice.custom.yaml` 和 `weasel.custom.yaml`。已有自定义配置可以从备份中找回并手动合并。安装期间小狼毫会暂时退出。

### 指定安装目录

脚本会尝试常见的小狼毫安装位置。使用其他版本或自定义路径时，显式传入目录。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 `
  -UserDir 'D:\Rime' `
  -WeaselDir 'C:\Program Files\Rime\weasel-0.18.0'
```

### 可选参数

```powershell
# 跳过云联想后台与任务安装
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -NoCloud

# 跳过万象模型下载和校验
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -NoWanxiang

# 复制云联想后台程序，跳过登录任务注册
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -NoScheduledTasks
```

`-NoWanxiang` 仍会安装引用万象模型的方案补丁，适合已有模型或准备另行放置模型的情况。`-NoScheduledTasks` 需要另行启动 `wenyun_worker.exe` 才能使用云联想。`-NoCloud` 跳过本次后台安装，同时移除本次安装补丁中的云开关和滤镜。跳过后台或任务安装时，已有登录任务需自行管理。

## 使用与验收

安装后在小狼毫中选择“雾凇拼音”。按 `Ctrl` 加反引号键打开方案菜单，使用“云关／云开”控制云联想。

在仓库目录运行验收脚本。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify.ps1
```

使用自定义目录或安装选项时，验收脚本也需要相同参数。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify.ps1 `
  -UserDir 'D:\Rime' `
  -WeaselDir 'C:\Program Files\Rime\weasel-0.18.0' `
  -NoCloud
```

验收脚本检查编译后的雪见布局、字体与图标字形、滤镜数量、版本清单、模型摘要和后台进程。候选框显示、实际候选顺序、云服务响应和个人词库学习效果，需要在记事本等应用中实际输入确认。

### 雪见与候选标记

- **你好 ✓　你号 ☁**　云端首条有效结果与本地完整首选相同，首选原注释后追加 ✓。首条不同结果移到第二位，只有相同结果时第二位保留本地候选。
- **削减　雪见 ☁**　云端首选不同，本地首选保持第一位，云候选排第二位。以上为示例，实际结果受词库和服务响应影响。
- ✓ 和 ☁ 仅显示在注释区。选择候选时只上屏文字。

正文优先使用 Noto Serif SC，回退到 SimSun。序号使用 Palatino Linotype 或 Segoe UI，注释使用 Segoe UI Symbol 或 Microsoft YaHei。字体取自 Windows 本机。如出现方框，请运行验收脚本查看缺失的字形。

### 云联想范围

当前云适配处理长度为 4 至 64 的连续小写英文字母输入，要求存在元音、光标位于输入末尾、首候选起点为零。繁体模式、带分隔符的拼音和局部选词后的输入会跳过查询。

开启后，符合条件的拼音会发送到云联想服务。Lua 通过本机命名管道通知 Go 后台开始查询。本地候选先出现，第二位的空白正文和 ☁ 注释表示正在等待。此时按 2 或点击占位不会上屏，空格默认选择本地首选。

最后一个字母松开时，处理器检查当前拼音的结果，最多再等 40 毫秒。结果可用时，第二位填入云候选；超时、空结果或后台断开时恢复本地列表。翻页或移动到后续候选后，处理器会避免刷新打断选择。此实验依赖前端转发松键事件。没有新输入事件时，迟到的响应仅供下次查询使用。命名管道与界面绘制时间另计。

Go 后台最多同时处理两个请求，连续补全时优先保留最新拼音。相同拼音复用在途请求，其他新请求保留 60 毫秒节流。网络超时配置为 0.22 秒，缓存有效期为 60 秒，最多保留 128 项。

本分支仅供测试。使用同一份包中的 Go 后台、Lua 和方案补丁。运行完整更新会切换到最新正式版。测试包与现用版本共用配置和登录任务，建议在独立 Windows 测试账户中使用。

## 备份恢复与个人词库

备份默认位于 `%APPDATA%` 下的 `Rime-backup-时间戳`。自定义用户目录时，备份位于该目录的同级。

在仓库目录传入实际备份路径。恢复脚本会先备份当前目录，再覆盖同名文件并重新部署。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 `
  -RestoreBackup "$env:APPDATA\Rime-backup-实际时间戳"
```

自定义用户目录时一并传入 `-UserDir`。恢复命令会把备份内容复制回用户目录，安装后新生成的额外文件需要按需另行处理。恢复旧 Python 版备份时，请另行核对后台任务。

本包将雾凇用户词库名称设为 `ice_personal`。首次使用时由 Rime 创建相应数据库。已有朙月或其他方案的学习记录，需要另行在本机迁移，当前安装脚本只安装配置和运行组件。

## 东风破配方

根目录的 [rime-ezsetup.recipe.yaml](rime-ezsetup.recipe.yaml) 安装自定义 YAML 补丁和 Lua 云联想文件。

该配方适用于已经准备好雾凇方案及模型的用户。Windows 完整安装请使用本仓库的 `scripts/install.ps1`，以便下载固定上游版本、安装模型并配置后台任务。

## 稳定更新

先将完整安装包解压到固定目录。初次安装使用 **install.cmd**。旧版用户可将新版工具解压到新目录，直接运行 **update.cmd**。更新需要 GitHub 上已有本项目的正式 Release，脚本会核对 GitHub 资产的 SHA-256。

| 入口 | 用途 |
| --- | --- |
| update.cmd | 获取最新稳定包，用新版安装脚本备份并部署。沿用上次安装选项，覆盖同名自定义 YAML。 |
| update-dictionaries.cmd | 仅更新稳定版中的中英文词库。遇到本地修改与新版冲突时中止。词库内容相同时跳过部署。 |
| verify.cmd | 检查已安装的版本、词库、主题、模型及云后台。 |
| restore.cmd | 按编号选择同级备份目录，覆盖同名文件并重新部署。恢复前会再次备份。 |

默认目录为 %APPDATA%\Rime。使用自定义目录时，每个入口都要传入对应的 -UserDir 和 -WeaselDir。完整更新会保留已有自定义短语，个人数据库留在本机。旧版缺少安装选项记录时，脚本根据本机模型、云开关、后台程序和任务推断。要更改功能组合，请重新运行 install.cmd。

### 可选的词库周更

默认关闭。在解压目录打开 PowerShell，按需运行其中一条命令。

    .\update-dictionaries.cmd -EnableWeekly
    .\update-dictionaries.cmd -DisableWeekly

计划任务 RimeEZSetupWeekly 按本机时间每周日 12:00 检查，错过后补跑。请保留解压目录，移动前先取消任务。发生词库变更时会备份当前用户目录、短暂退出小狼毫并重新部署。请留出足够的备份空间。部署失败时尝试回滚并重新部署。小狼毫有新版时，手动更新命令会提示用户自行升级。

### 维护者与 GitHub Actions

[版本清单](versions.json) 锁定雾凇源码、万象 LTS 文件及 Windows 验收使用的小狼毫安装包。OpenCC 数据、Lua 与雾凇一起更新。雪见和云联想适配由本项目维护。

[Windows package](https://github.com/javilak/rime-ezsetup/blob/main/.github/workflows/maintenance.yml) 每周一北京时间 10:17 检查雾凇 main 和万象 LTS，比较 SHA-256，并报告小狼毫和雪见版本。变更通过 Windows 隔离编译、主题、云滤镜和中文上屏检查后，工作流创建仅修改 versions.json 的 PR，等待维护者审核。失败详情见 Actions 日志。合并到 main 后再次验收，成功才发布带校验文件的稳定包。推送到 main 也会触发该发布流程。

仓库需启用 Actions，并在 Settings → Actions → General 允许 GitHub Actions 创建 PR。工作流按任务申请 contents: write 和 pull-requests: write。首次推送后请确认 Releases 中已有正式包。也可在 Actions → Windows package → Run workflow 选择 refresh 检查依赖、validate 验收锁定版本或 release 从 main 发布。自动 PR 使用内置令牌，审核时请查看创建 PR 的那次 Windows 测试结果。

本地打包需要 Go 1.25+，使用 Python 3.11 或以上，在仓库根目录运行 python .github/ci/package.py，输出位于 dist。

## 仓库内容

- [README.md](README.md) 提供安装与使用说明。
- [scripts/install.ps1](scripts/install.ps1) 下载上游并安装 Windows 组件。
- [scripts/verify.ps1](scripts/verify.ps1) 检查安装文件、模型哈希和后台任务。
- [worker](worker) 包含常驻云联想服务的 Go 源码和测试。
- [lua/wenyun.lua](lua/wenyun.lua) 和 [lua/wenyun/json.lua](lua/wenyun/json.lua) 提供 Rime 端云联想适配。
- `*.custom.yaml` 保存方案、开关、模糊音和外观补丁。
- [versions.json](versions.json) 保存上游 commit 与模型校验信息。

个人 userdb、同步数据、日志、备份、构建产物及大模型通过 `.gitignore` 排除，均留在用户本机。

## 验证范围

隔离环境使用小狼毫 0.18.0 自带的 librime 编译方案和雪见配置，加载万象模型，并用固定云响应验证候选排序、标记与上屏。安装测试用本地下载样本、独立管道和真实 Go 进程，模拟任务计划、服务启停和部署命令。实际桌面显示、在线返回与登录自启请在目标电脑确认。

## 来源与许可证

本仓库自定义内容采用 [GPL-3.0](LICENSE)。雪见主题（On the Roof，MIT）、雾凇拼音、万象模型、OpenCC、问云参考实现和 Lua JSON 库各自遵循上游许可证，来源、归属和许可原文见 [第三方来源与许可证](docs/THIRD-PARTY-NOTICES.md) 及 [licenses](licenses)。
