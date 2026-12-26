# 构建 TokenEyes / Build TokenEyes

## Windows x64

请参阅 [Windows 构建与测试步骤](../Windows/README.md#从源码构建)。See the [Windows build instructions](../Windows/README.md).

## macOS 环境

在 Apple 芯片 Mac 上使用带 macOS 26 或更新 SDK 的 Xcode 或 Command Line Tools。应用使用系统自带的 SwiftUI、AppKit 和 Charts。编译和安装应用都不需要 Python。只有制作 DMG 时会用到 Python 和 dmgbuild。

The release targets Apple silicon and macOS 26 or later. Build on a Mac with the macOS 26 SDK or newer. Python is only needed for packaging.

## 从源码运行

在仓库根目录执行以下命令。保留根目录的 `LICENSE`，构建脚本会把它放进应用资源目录。

Run these commands from the repository root. The build copies the MIT license into the app bundle.

```sh
cd macOS
sh build.sh
codesign --verify TokenEyes.app
open TokenEyes.app
```

若已运行其他版本，请先退出，避免混淆。默认生成当前处理器架构的本地临时签名应用。此仓库没有绑定开发者账号或签名证书。

## 验证用量查询

应用依赖安装在 `/Applications/ChatGPT.app` 的桌面版及其内置 Codex。若只有独立 CLI 或 ChatGPT 安装在其他路径，额度查询可能失败。实际调用路径见 `main.swift` 的 `codex(_:home:)`。

完成 Codex 订阅账号登录后，在 `macOS/` 中运行以下命令。它会检查额度颜色、数字格式、项目筛选和账号隔离，然后读取本地历史并请求真实额度。未登录、离线或日志损坏都可能导致检查失败。

The check requires a local Codex subscription sign-in and a network connection. Its output can contain private usage and plan information. Redact it before sharing.

```sh
./TokenEyes.app/Contents/MacOS/TokenEyes --check
```

## 生成 DMG

以下命令在已完成构建的 `macOS/` 目录中执行。建议使用干净的工作副本，避免将旧应用资源或同步目录的 Finder 属性带入磁盘映像。

Run in `macOS/` after building. Use a clean working copy. The packaging tool runs in a temporary virtual environment.

```sh
work=$(mktemp -d)
python3 -m venv "$work/venv"
"$work/venv/bin/python" -m pip install dmgbuild==2.0.0
image=TokenEyes-1.0-macOS-arm64.dmg
"$work/venv/bin/dmgbuild" -s installer/settings.py TokenEyes "$image"
hdiutil verify "$image"
shasum -a 256 "$image" > SHA256SUMS.txt
```

发布前确认产物架构为 arm64，并在挂载后检查 `Applications` 链接和应用签名。安装窗口由 `installer/settings.py` 和两份分辨率不同的背景图控制。发布时将 DMG 与校验文件放入同一 Release。每次重新打包都要更新校验值。

The build is ad hoc signed. Developer ID signing and Apple notarization are separate release steps and are not performed by these scripts.
