# TokenPilot

直接在 Codex 发任务。TokenPilot 在提交时估算用量，拦截重复读取，折叠连续重复日志，并在工具连续失败时暂停后续调用。默认只在本地处理。想要进一步减少输入，可单独启用 DeepSeek Flash 筛选授权日志，或在命令行用它先精简任务再执行。

| 组件 | 何时使用 | 需要 DeepSeek 密钥吗 |
| --- | --- | --- |
| Codex Hook | 提交前预估、读取去重、日志折叠、循环暂停 | 仅在授权日志筛选时需要 |
| 命令行 run | 从标准输入读取任务并调用 Codex CLI | 仅在指定 `--deepseek` 时需要 |
| Mac App | 配置规则、查看用量与报告、恢复工具调用 | 不需要 |
| App 内的优化工作台 | 可选的手动清理、提示词精简、会话交接与用量对照 | 仅在调用 DeepSeek 时需要 |

## 快速开始

需要 macOS 14 或更高版本和支持 [Hooks](https://developers.openai.com/codex/hooks/) 的 Codex，使用默认的 `~/.codex` 目录。基础功能无需 DeepSeek 密钥。

**[下载 TokenPilot 0.5.0 · Mac 版（Apple 芯片）](https://raw.githubusercontent.com/shilongwen-1/tokenpilot/cb2f231e1a475cea1c0434848700bfe8a8a64972/TokenPilot-0.5.0-macOS-arm64.zip)** · [在 GitHub 查看压缩包](https://github.com/shilongwen-1/tokenpilot/blob/downloads/TokenPilot-0.5.0-macOS-arm64.zip)

1. 解压 ZIP，将 TokenPilot 拖入「应用程序」并打开。应用仅作本地签名，未获 Apple 公证。如果系统拦截，请先核实来源，参阅 [Apple 的安全说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)，也可选择下方的源码构建。
2. 在「自动保护」点「安装 Hook」。从 0.4.x 升级时点「更新 Hook」，重启 Codex。在 Codex「设置 → Hooks」或 CLI 的 `/hooks` 中核对并信任指向 `TokenPilot/tokenpilot-hook` 的三项事件。如果列表没有更新，重启 Codex。已有接入显示「已就绪」时可跳过安装和审阅。
3. 照常给 Codex 发任务，例如「读取 app.log，找出最后一个错误码」。可以退出 TokenPilot。只有命中规则时才会计入节省报告。

<details>
<summary>核对安装包</summary>

`TokenPilot-0.5.0-macOS-arm64.zip` 对应的 SHA-256 为 `ad58050c6de5eb856d3bf8b83855c6ca61dd0102b30605fc27bff48e717db207`。如需验证，在下载目录运行 `shasum -a 256 TokenPilot-0.5.0-macOS-arm64.zip`。

</details>

### 为什么有三项

Codex 在三个时机调用同一个本地程序。提交前估算本轮用量，工具执行前拦截未变文件的重复读取，执行后折叠重复日志并记录连续失败。日常发任务无需再次确认。

桌面端的提交事件不能替换输入框原文。粘贴到正文的日志不经过工具压缩。需要逐行原文时，在任务开头加 `[TP:RAW]`。

### 可选的 DeepSeek 自动优化

- **在 Codex 内筛选长日志**。先在「偏好设置」保存自己的密钥，在「自动保护」点「选择日志并开启」。只选可以外发的 `.log` 文件。之后 Codex 读取该文件时，先尝试本地折叠，再按条件请求 Flash 筛选普通行。每轮最多一次，每天最多六次。点击「关闭」撤回授权。
- **提交前精简多行任务**。需要在终端能运行 `codex`。在项目目录执行下面的命令。它预估正文和整轮用量，按需调用 Flash，只将最后选中的版本送入 `codex exec`。去掉 `--deepseek` 可仅用本地规则。

```bash
tp="$HOME/Library/Application Support/TokenPilot/tokenpilot-hook"
"$tp" run --deepseek < task.txt
```

如只想检查结果，用 `preview` 替换 `run`。预览不提交到 Codex，联网筛选仍会产生费用。同一类筛选最近一次通过的结果可在 10 分钟内本地复用，无需再次请求 API。命令支持 `DEEPSEEK_API_KEY` 或已授权的钥匙串条目。不要把密钥写到命令、项目文件或日志中。详细规则见[使用指南](docs/usage.md)。

## 从源码构建

需要 Apple Command Line Tools，缺少时先运行 `xcode-select --install`。

```bash
git clone --single-branch https://github.com/shilongwen-1/tokenpilot.git
cd tokenpilot
./build.sh
open build/TokenPilot.app
```

如果只需要命令行，在仓库目录用以下两条命令替代最后两行，随后在 Codex 完成上面的审阅。两种方式共用配置。

```bash
./build.sh --hook-only
./build/tokenpilot-hook install
```

## 统计范围

报告按今日和近 7 天汇总折叠行数、工具文本字节差、预计减少的输入 Token、拦截与暂停次数。按字符估算的输入差、DeepSeek API 实耗和手动对照均分别展示。实际会员额度以 Codex 为准。DeepSeek 联网功能按调用计费。项目与 OpenAI、DeepSeek 无隶属关系。

[使用与移除](docs/usage.md) · [安全与隐私](SECURITY.md) · [版本记录](CHANGELOG.md) · [项目结构](CONTRIBUTING.md)

## 许可状态

本仓库公开源码供查阅，目前未授予开源许可证。除适用法律或平台条款另有规定外，如需复制、修改、分发或用于其他项目，请先联系作者取得许可。
