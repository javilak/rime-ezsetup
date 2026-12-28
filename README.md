# Rime EZ Setup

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
- 启用云联想后台时需要 Python 3，并能通过 `py` 或 `python` 调用。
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

升级时会先停止指向同一脚本的旧任务，等待后台退出。新后台启动后会通过本地管道核对进程 ID 和脚本 SHA-256。云联想后台通过登录任务 `RimeWenyunWorker` 启动。最后调用 `WeaselDeployer.exe /deploy` 并启动小狼毫服务。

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
# 跳过云联想后台脚本与任务安装，此时无需 Python
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -NoCloud

# 跳过万象模型下载和校验
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -NoWanxiang

# 复制云联想后台脚本，跳过登录任务注册
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -NoScheduledTasks
```

`-NoWanxiang` 仍会安装引用万象模型的方案补丁，适合已有模型或准备另行放置模型的情况。`-NoScheduledTasks` 需要另行启动 `wenyun_worker.py` 才能使用云联想。`-NoCloud` 跳过本次后台安装，同时移除本次安装补丁中的云开关和滤镜。跳过后台或任务安装时，已有登录任务需自行管理。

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

开启后，符合条件的拼音会发送到云联想服务。Lua 与 Windows Python 后台通过本机命名管道通信，后台负责网络查询。网络超时配置为 0.22 秒。前台通常等待最多 28 毫秒，连续输入至少 16 个字母且相邻查询间隔达到 90 毫秒时，预算放宽至 55 毫秒。管道读写和界面渲染另计。

后台按线程复用 HTTPS 连接，最多同时查询两个拼音。相同拼音共享在途请求，距离上次新请求不足 60 毫秒时跳过新的网络请求。迟到的结果收集到 60 秒缓存，最多保留 128 项，供下次查询使用。当前候选列表不会自动刷新。

## 备份恢复与个人词库

备份默认位于 `%APPDATA%` 下的 `Rime-backup-时间戳`。自定义用户目录时，备份位于该目录的同级。

在仓库目录传入实际备份路径。恢复脚本会先备份当前目录，再覆盖同名文件并重新部署。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 `
  -RestoreBackup "$env:APPDATA\Rime-backup-实际时间戳"
```

自定义用户目录时一并传入 `-UserDir`。恢复命令会把备份内容复制回用户目录，安装后新生成的额外文件需要按需另行处理。恢复命令只处理文件，后台任务需另行核对。

本包将雾凇用户词库名称设为 `ice_personal`。首次使用时由 Rime 创建相应数据库。已有朙月或其他方案的学习记录，需要另行在本机迁移，当前安装脚本只安装配置和运行组件。

## 东风破配方

根目录的 [rime-ezsetup.recipe.yaml](rime-ezsetup.recipe.yaml) 安装自定义 YAML 补丁和 Lua 云联想文件。

该配方适用于已经准备好雾凇方案及模型的用户。Windows 完整安装请使用本仓库的 `scripts/install.ps1`，以便下载固定上游版本、安装模型并配置后台任务。

## 上游版本与更新

固定下载信息保存在 [versions.json](versions.json)。

- 雾凇拼音固定 commit 为 `1b6b7d8f02889df9a7fb17e6597bcb4b3835c8f9`。
- 万象模型使用 LTS 下载通道的 `wanxiang-lts-zh-hans.gram`，安装时必须匹配清单中的 SHA-256。
- OpenCC 配置、词库及配套 Lua 随固定雾凇版本安装。

更新本仓库后重新运行安装脚本，会按当前 `versions.json` 中的版本重新安装并生成一次新备份。更新上游固定版本时，请同步修改压缩包地址和 SHA-256，并核对 YAML 补丁所依赖的开关顺序及相关组件。

## 仓库内容

- [README.md](README.md) 提供安装与使用说明。
- [scripts/install.ps1](scripts/install.ps1) 下载上游并安装 Windows 组件。
- [scripts/verify.ps1](scripts/verify.ps1) 检查安装文件、模型哈希和后台任务。
- [scripts/wenyun_worker.py](scripts/wenyun_worker.py) 提供后台查询服务。
- [lua/wenyun.lua](lua/wenyun.lua) 和 [lua/wenyun/json.lua](lua/wenyun/json.lua) 提供 Rime 端云联想适配。
- `*.custom.yaml` 保存方案、开关、模糊音和外观补丁。
- [versions.json](versions.json) 保存上游 commit 与模型校验信息。

个人 userdb、同步数据、日志、备份、构建产物及大模型通过 `.gitignore` 排除，均留在用户本机。

## 验证范围

隔离环境使用小狼毫 0.18.0 自带的 librime 编译方案和雪见配置，加载万象模型，并用固定云响应验证候选排序、标记与上屏。安装测试用本地下载样本、独立管道和真实 Python 进程，模拟任务计划、服务启停和部署命令。实际桌面显示、在线返回与登录自启请在目标电脑确认。

## 来源与许可证

本仓库自定义内容采用 [GPL-3.0](LICENSE)。雪见主题（On the Roof，MIT）、雾凇拼音、万象模型、OpenCC、问云参考实现和 Lua JSON 库各自遵循上游许可证，来源、归属和许可原文见 [第三方来源与许可证](docs/THIRD-PARTY-NOTICES.md) 及 [licenses](licenses)。
