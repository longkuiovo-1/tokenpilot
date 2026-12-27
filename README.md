# TokenPilot

用 Codex 时，直接在原来的输入框里发任务。TokenPilot 通过本地 Hook 在提交前估算用量、拦截重复读取、在模型看到工具结果前折叠重复日志，并在工具连续失败时暂停后续调用。无需复制提示词，也无需让 Mac 应用常驻。

| 组件 | 何时使用 | 需要 DeepSeek 密钥吗 |
| --- | --- | --- |
| Codex Hook | 提交任务和调用工具时自动运行 | 不需要 |
| Mac App | 配置规则、查看用量与报告、恢复工具调用 | 不需要 |
| App 内的优化工作台 | 可选的手动清理、提示词精简、会话交接与用量对照 | 仅在调用 DeepSeek 时需要 |

## 快速开始

需要 macOS 14 或更高版本、Apple Command Line Tools 和支持 [Hooks](https://developers.openai.com/codex/hooks/) 的 Codex。缺少编译工具时先运行 `xcode-select --install`。

### 只装 Hook

```bash
git clone https://github.com/shilongwen-1/tokenpilot.git
cd tokenpilot
./build.sh --hook-only
./build/tokenpilot-hook install
```

重启 Codex，在桌面端的「设置 → Hooks」或 Codex CLI 的 `/hooks` 中审阅指向 `TokenPilot/tokenpilot-hook` 的三项事件。经你信任后，Codex 才会调用它们。

直接让 Codex 读取项目里的日志，例如「读取 app.log，找出最后一个错误码」。读取工具返回大量相同的普通日志时，TokenPilot 保留一份并标明次数，保留警告和错误行。需要逐行原文时，在任务开头加 `[TP:RAW]`。

Hook 不改写输入框里的文字，不切换 Codex 模型，也不会向 DeepSeek 发送数据。粘贴到正文的日志不经过工具压缩。可在 Mac App 限制正文长度，默认只预估。运行 `./build/tokenpilot-hook status` 查看最近事件与统计，运行 `./build/tokenpilot-hook uninstall` 移除接入。

### 使用图形界面

在仓库目录执行以下命令。

```bash
./build.sh
open build/TokenPilot.app
```

首次使用可以在「自动保护」点击「安装 Hook」，然后完成上面的信任步骤。两种方式共用配置，选一种即可。「最近事件」可以确认 Codex 是否调用了 Hook。

## 统计范围

报告按今日和近 7 天汇总折叠行数、工具文本字节差、预计减少的输入 Token、拦截与暂停次数。DeepSeek 对照数据单独展示，不能换算成 Codex 会员额度。工作台的联网功能按调用计费。项目与 OpenAI、DeepSeek 无隶属关系。

[使用与移除](docs/usage.md) · [安全与隐私](SECURITY.md) · [版本记录](CHANGELOG.md) · [项目结构](CONTRIBUTING.md)

## 许可状态

本仓库公开源码供查阅，目前未授予开源许可证。除适用法律或平台条款另有规定外，如需复制、修改、分发或用于其他项目，请先联系作者取得许可。
