# TokenPilot

macOS 菜单栏里的 Codex 用量助手。查看每轮任务的输入、缓存和输出，在提交前合并重复日志，或用 DeepSeek 精简任务、整理会话交接记录。

[使用指南](docs/usage.md) · [Token 对照实验](docs/benchmarks.md) · [隐私与安全](SECURITY.md) · [参与开发](CONTRIBUTING.md) · [版本记录](CHANGELOG.md)

![TokenPilot 深色概览，演示数据](docs/images/overview.png)

## 快速开始

面向 macOS 14 及以上版本，需要 Apple Command Line Tools。已在 Apple 芯片 Mac 上构建测试。使用系统 Swift、SwiftUI 和 Charts，无第三方依赖。首次安装编译工具可运行 `xcode-select --install`，等待安装完成。

```bash
git clone https://github.com/shilongwen-1/tokenpilot.git
cd tokenpilot
./test.sh
./build.sh
open build/TokenPilot.app
```

不配置 API Key 也可以查看用量、接收提醒和清理重复日志。使用模型功能时，在「偏好设置」保存自己的 [DeepSeek 密钥](https://platform.deepseek.com/)。调用费用由 DeepSeek 单独收取。

## 怎么用

| 目标 | 操作 |
| --- | --- |
| 预测消耗 | 在「优化工作台」输入任务，选择附加上下文。应用根据任务类型、文本量和本机历史给出区间。 |
| 选择模型 | 查看 Flash 或 Pro 和思考强度建议，按需采用。只调整工作台的辅助模型。 |
| 减少输入 | 先点「仅本地清理」。需要语义精简时再预览并确认外发。检查结果后拷贝到 Codex。 |
| 监控异常 | 在「任务监控」搜索模型或编号，查看重复操作、连续错误和预算提醒。 |
| 继续长对话 | 载入任务所在会话，选择简短、标准或详细交接，核对关键信息后带到新会话。 |

![工作台合并重复日志的示例](docs/images/workbench.png)

## 哪种方式更省

在四组固定的合成任务上，使用 DeepSeek Flash 真实执行并核对答案。以下数字包含输入和输出，模型精简列还计入编辑调用。

| 执行方式 | 合计 tokens | 正确答案 |
| --- | ---: | ---: |
| 原文直接执行 | 2,300 | 4 / 4 |
| 本地清理后执行 | 534 | 4 / 4 |
| 本地清理、模型精简后执行 | 1,673 | 4 / 4 |

两组重复日志贡献了全部净缩减。四次模型编辑都触发回退，因此这组样本中本地处理更划算。小样本无法推断日常节省比例、Codex 会员扣减量或质量保证。详见[原始计数、首次失败和复现实验](docs/benchmarks.md)。

## 使用边界

应用只读检查本地 Codex 会话文件，不修改 Codex 配置，不自动发送或暂停正在执行的任务。工作台有发送前预览。额度来自未过期的历史快照，可能滞后。图片采用模拟数据。项目与 OpenAI、DeepSeek 无隶属关系。

## 许可状态

本仓库公开源码供查阅，目前未授予开源许可证。除适用法律或平台条款另有规定外，如需复制、修改、分发或用于其他项目，请先联系作者取得许可。
