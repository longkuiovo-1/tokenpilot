# 参与开发

从 main 新建分支。视图位于 Sources/Dashboard.swift 和 Sources/Workbench.swift，状态调度在 State.swift，会话解析在 Monitor.swift，网络与钥匙串在 Service.swift，清理与复用计算在 Optimizer.swift。Resources 保存包元数据。应用图标在 scripts/Icon.swift 中生成。

提交前运行 `./test.sh` 和 `./build.sh`。测试使用临时文件，无需 API Key。修改 UI 后，检查浅色、深色与窄窗口。涉及 Token 计算时，请使用合成样本，说明是否包含编辑请求、输出和缓存。联网对照实验会计费，属于可选验证。

```bash
git switch -c feat/short-description
./test.sh
./build.sh
git status --short
git add Sources Tests
git diff --cached --check
git diff --cached
git commit -m "feat: describe the change"
git push -u origin feat/short-description
```

如果没有写权限，请先 Fork 并将 origin 指向自己的副本。推送后在 GitHub 创建 Pull Request，描述问题、变化与验证结果。不要提交本机构建、私钥、个人会话或真实用量数据。
