# 第三方来源与许可证

本仓库采用轻量上游拉取方式。雾凇拼音、其词库、Lua 脚本与 OpenCC 数据不作为副本提交，Windows 安装脚本从 `versions.json` 指定的固定雾凇拼音 commit 拉取。万象模型从其 LTS Release 下载到用户本机，并按 SHA-256 校验。

## 紙上四時 · 雪见 Fuji v1.0.0

[On the Roof / squirrel-paper-seasons](https://github.com/on-the-roof/squirrel-paper-seasons) · Copyright (c) 2026 On the Roof · [MIT 授权原文](../licenses/paper-fuji-MIT.txt)。授权文本取自发行包 paper-seasons-fuji-1.0.0/LICENSE。

本包将鼠须管的雪见配色与排版移植至小狼毫 0.18.0，改用普通数字序号与系统字体回退，注释区用于云候选提示。字体由用户系统提供。

## 雾凇拼音、词库、Lua 与 OpenCC 数据

- 项目：雾凇拼音 `iDvel/rime-ice`
- 项目主页：https://github.com/iDvel/rime-ice
- 本版 commit、下载地址和 SHA-256 见 [版本清单](../versions.json) 的 rime_ice。
- 上游许可证：GNU GPL v3.0，许可证原文保存在 `licenses/rime-ice-GPL-3.0.txt`，并作为本仓库顶层 `LICENSE`。
- 上游仓库内的 `cn_dicts`、`en_dicts`、`opencc` 和 `lua` 文件随雾凇拼音版本一起安装。其版权声明与许可证遵循上游文件及其附带说明。

## OpenCC

- 项目：https://github.com/BYVoid/OpenCC
- 上游许可证：Apache License 2.0，原文保存在 `licenses/opencc-Apache-2.0.txt`。
- 本安装包使用雾凇拼音仓库提供的 OpenCC 配置和数据文件，未单独拉取 OpenCC 程序源代码。

## 万象模型

- 项目：https://github.com/amzxyz/rime-wanxiang-data
- 下载通道：LTS
- 文件：`wanxiang-lts-zh-hans.gram`
- 上游许可证：Creative Commons Attribution 4.0 International（CC BY 4.0），原文保存在 `licenses/wanxiang-CC-BY-4.0.txt`。
- 归属信息：万象数据与语法模型，项目作者 amzxyz，来源仓库 `amzxyz/rime-wanxiang-data`。安装包原样下载模型文件，不修改模型内容。
- 文件摘要见 [版本清单](../versions.json) 的 wanxiang.sha256。
- 模型不进入 Git 历史。安装脚本下载后校验该摘要。

## 问云参考实现

- 项目：https://github.com/xing133/rime-wenyun
- 上游许可证为 MIT，Copyright (c) 2026 GengXinyuan，原文保存在 `licenses/rime-wenyun-MIT.txt`。
- 本仓库的 Windows 命名管道与后台查询适配参考问云项目，修改涉及后台通信、自动查询和候选排序。

## Lua JSON 库

- 项目：https://github.com/rxi/json.lua，版本 0.1.2
- 许可证：MIT，原文保存在 `licenses/rxi-json-MIT.txt`。
- 源文件保留其版权和许可证头。

## 小狼毫与 Rime

本仓库不分发小狼毫或 librime 二进制文件。用户需自行安装小狼毫。相关组件继续遵循其各自上游项目许可证。

## Go 常驻后台

Windows 版包含 Go 运行时、标准库和 golang.org/x/sys/windows。授权见 [Go BSD](../licenses/go-BSD.txt) 与 [x/sys BSD](../licenses/go-sys-BSD.txt)。后台源码、模块版本与校验记录随包提供，见 [worker](../worker)。

## 本仓库自定义文件

本仓库自定义的 Windows PowerShell/Go 安装与云联想代码，以及 YAML 补丁，按顶层 `LICENSE` 的 GPL-3.0 条款发布。第三方文件仍保留各自上游许可。
