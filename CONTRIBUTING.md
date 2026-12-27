# 项目结构与提交约定

- `Sources/Hook` 处理 Codex 事件。默认处理不联网，仅授权的日志筛选和明确指定的命令行精简可以调用 DeepSeek。
- `Sources/Shared` 管理预测、配置、用量统计和本地事件记录。
- `Sources` 顶层包含 SwiftUI 界面、会话扫描与可选的 DeepSeek 调用。
- `build.sh` 用系统 Swift 构建，并为本机运行生成临时签名。

请在本机分别构建独立 Hook 和完整应用，检查启用、移除与既有配置的兼容性。只暂存必要的源码、资源和文档。请将测试代码、运行结果、构建产物、密钥和个人数据留在仓库之外。提交前核对 `git diff --cached`。

公开源码的许可状态见 [README](README.md#许可状态)。
