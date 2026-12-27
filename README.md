# TokenPilot

用 Codex 时，直接在原来的输入框里发任务。TokenPilot 通过本地 Hook 估算用量、拦截重复读文件，并在工具连续失败时暂停后续调用。无需复制提示词，也无需让 Mac 应用常驻。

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

重启 Codex，在 Codex CLI 输入 `/hooks`，审阅并信任指向 TokenPilot 的三个事件。直接提交任务即可。Hook 在本机运行，保留原始提示词，不会自动调用 DeepSeek 或切换 Codex 模型。移除时运行 `./build/tokenpilot-hook uninstall` 并重启 Codex。

### 使用图形界面

在仓库目录执行以下命令。

```bash
./build.sh
open build/TokenPilot.app
```

首次使用可以在「自动保护」点击「启用 Hook」，然后完成上面的信任步骤。两种方式共用配置，选一种即可。「最近事件」可以确认 Codex 是否调用了 Hook。

## 统计范围

报告按今日和近 7 天汇总本机拦截、暂停与恢复次数。DeepSeek 对照数据单独展示，不能换算成 Codex 会员额度。工作台的联网功能按调用计费。项目与 OpenAI、DeepSeek 无隶属关系。

[使用与移除](docs/usage.md) · [安全与隐私](SECURITY.md) · [版本记录](CHANGELOG.md) · [项目结构](CONTRIBUTING.md)

## 许可状态

本仓库公开源码供查阅，目前未授予开源许可证。除适用法律或平台条款另有规定外，如需复制、修改、分发或用于其他项目，请先联系作者取得许可。
