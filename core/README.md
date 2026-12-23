# TokenEyes 共享核心

Rust 读取 Codex、Claude Code、Antigravity 和 WorkBuddy 的本地记录，按本地日期、项目和模型汇总。Codex 和 Antigravity 可通过各自的命令行程序查询额度。macOS 客户端负责查找程序、交互登录、时间范围筛选和界面展示。

## macOS 构建

在项目根目录运行。开发机需要 Swift、macOS 26 或更高版本的 SDK、Rust 和 Cargo。首次构建需要联网下载锁定的依赖。

```sh
sh macOS/build.sh
open TokenEyes.app
```

构建脚本将 Rust 静态库链接到应用并执行本地签名。运行应用无需安装 Rust。使用以下命令检查核心和客户端。

```sh
cargo test --locked --manifest-path core/Cargo.toml
TokenEyes.app/Contents/MacOS/TokenEyes --check
```

Rust 测试使用模拟数据。客户端自检还会读取当前 Codex 账号并查询额度，需要本机已登录且网络可用。

## 跨平台接口

[头文件](tokeneyes.h) 定义了 C ABI。客户端在后台线程调用同步函数 `tokeneyes_read`，传入以 NUL 结尾的 UTF-8 JSON 字符串。调用方读取返回值后必须调用 `tokeneyes_free` 一次。请求无效时返回空指针。

| 请求字段 | 含义 |
| --- | --- |
| `source` | `identity`、`codex`、`claude`、`gemini` 或 `workbuddy` |
| `home` | 用户主目录的绝对路径，核心在其下查找工具数据 |
| `profile` | 可选的 Codex 登录目录，默认为主目录下的 `.codex` |
| `cli` | 可选的可信可执行文件绝对路径，省略时只读本地数据 |

仅由本机客户端提供路径，尤其不能将会话或外部输入中的路径用作 `cli`。登录凭据和会话正文不包含在返回值中。返回值可能包含邮箱和项目路径，避免写入日志。

`days` 按本地日历日期 YYYY-MM-DD 分组，每天的 `projects` 按项目汇总，`models` 按项目再按模型分组。计数包含 `input`、`output` 和 `total`。缺少额度时 `limits` 为空，部分记录未能读取时检查 `incomplete`。WorkBuddy 的 `buddyCalls[].dateMs` 使用 Unix 毫秒，`reset` 和额度窗口的 `resetsAt` 使用 Unix 秒。

## Windows 接入

在配置好 Rust MSVC 工具链及 C++ 构建工具的 Windows 机器上，从项目根目录执行以下命令。

```powershell
cargo build --release --locked --manifest-path core/Cargo.toml
```

预期产物为 `core/target/release/tokeneyes_core.dll`。Windows 端可通过 C# P/Invoke 绑定同一接口。Windows 构建使用随依赖编译的 SQLite。客户端界面、程序路径查找和 Windows 实机验证尚未完成。
