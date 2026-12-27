# TokenPilot

用 Codex 时，直接在原来的输入框里发任务。TokenPilot 通过本地 Hook 在提交前估算用量、拦截重复读取、在模型看到工具结果前折叠重复日志，并在工具连续失败时暂停后续调用。无需复制提示词，也无需让 Mac 应用常驻。

| 组件 | 何时使用 | 需要 DeepSeek 密钥吗 |
| --- | --- | --- |
| Codex Hook | 提交任务和调用工具时自动运行 | 不需要 |
| Mac App | 配置规则、查看用量与报告、恢复工具调用 | 不需要 |
| App 内的优化工作台 | 可选的手动清理、提示词精简、会话交接与用量对照 | 仅在调用 DeepSeek 时需要 |

## 快速开始

需要 macOS 14 或更高版本和支持 [Hooks](https://developers.openai.com/codex/hooks/) 的 Codex，使用默认的 `~/.codex` 目录。自动保护在本机运行，无需 DeepSeek 密钥。

**[下载 TokenPilot 0.4.2 · Mac 版（Apple 芯片）](https://raw.githubusercontent.com/shilongwen-1/tokenpilot/d99d67e84ec1b10b8b68e1c392810408e1861fe5/TokenPilot-0.4.2-macOS-arm64.zip)** · [在 GitHub 查看压缩包](https://github.com/shilongwen-1/tokenpilot/blob/downloads/TokenPilot-0.4.2-macOS-arm64.zip)

1. 解压 ZIP，将 TokenPilot 拖入「应用程序」并打开。应用仅作本地签名，未获 Apple 公证。如果系统拦截，请先核实来源，参阅 [Apple 的安全说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)，也可选择下方的源码构建。
2. 在「自动保护」点一次「安装 Hook」。在 Codex「设置 → Hooks」或 CLI 的 `/hooks` 中核对并信任指向 `TokenPilot/tokenpilot-hook` 的三项事件。如果列表没有更新，重启 Codex。已有接入显示「已就绪」时可跳过安装和审阅。
3. 照常给 Codex 发任务，例如「读取 app.log，找出最后一个错误码」。可以退出 TokenPilot。只有命中规则时才会计入节省报告。

<details>
<summary>核对安装包</summary>

`TokenPilot-0.4.2-macOS-arm64.zip` 对应的 SHA-256 为 `6f8ad80b16972b55c3e382a285dababdc49a001b7ba30bbbf7c1badeac2ae4f1`。如需验证，在下载目录运行 `shasum -a 256 TokenPilot-0.4.2-macOS-arm64.zip`。

</details>

### 为什么有三项

Codex 在三个时机调用同一个本地程序。提交前估算本轮用量，工具执行前拦截未变文件的重复读取，执行后折叠重复日志并记录连续失败。日常发任务无需再次确认。

自动保护不会改写输入框里的文字、切换 Codex 模型或向 DeepSeek 发送数据。粘贴到正文的日志不经过工具压缩。需要逐行原文时，在任务开头加 `[TP:RAW]`。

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

报告按今日和近 7 天汇总折叠行数、工具文本字节差、预计减少的输入 Token、拦截与暂停次数。DeepSeek 对照数据单独展示，不能换算成 Codex 会员额度。工作台的联网功能按调用计费。项目与 OpenAI、DeepSeek 无隶属关系。

[使用与移除](docs/usage.md) · [安全与隐私](SECURITY.md) · [版本记录](CHANGELOG.md) · [项目结构](CONTRIBUTING.md)

## 许可状态

本仓库公开源码供查阅，目前未授予开源许可证。除适用法律或平台条款另有规定外，如需复制、修改、分发或用于其他项目，请先联系作者取得许可。
