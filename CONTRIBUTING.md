# 参与 TokenEyes

## 报告问题

请说明 macOS 与 ChatGPT 桌面版版本、问题出现的位置、复现步骤、预期结果和实际结果。涉及用量差异时，说明选中的时间范围、账号类型和本地时区即可。请用虚构数字代替私人数据，先阅读[隐私说明](PRIVACY.md)。

## 提交修改

1. 从仓库根目录按[构建指南](docs/BUILD.md)编译。尽量使每次提交只解决一个问题。
2. 修改统计逻辑时，使用虚构会话数据，并为临界值补充断言。现有自检位于 `macOS/main.swift` 的 `--check` 分支。
3. 修改界面时，同时检查主页和菜单栏面板。测试浅色和深色、切换项目与时段、悬停显示精确值以及空记录状态。
4. 在 Pull Request 中写明修改原因、验证步骤和未覆盖的情况。提交前检查暂存文件，排除应用包、安装包、账号、日志和备份。

## Reporting issues in English

Include the macOS and ChatGPT desktop versions, reproduction steps, expected behavior and actual behavior. Use synthetic data. For pull requests, describe what changed and how you tested both the main window and the menu bar panel. See the [build guide](docs/BUILD.md) and [privacy notes](PRIVACY.md).
