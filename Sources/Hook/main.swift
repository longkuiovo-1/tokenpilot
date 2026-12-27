import Foundation

// An unavailable assistant must not break unrelated client commands.
func respond(_ value: Map) -> Never {
  let data = (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8)
  FileHandle.standardOutput.write(data + Data([10]))
  exit(0)
}
let action = CommandLine.arguments.dropFirst().first
if action == "run" || action == "preview" {
  do { exit(try await submit(Array(CommandLine.arguments.dropFirst()))) } catch {
    diagnostic("任务未提交 · " + error.localizedDescription)
    exit(1)
  }
}
if action == nil || action == "--help" || action == "help" {
  print(
    """
    tokenpilot-hook install | status | uninstall
    tokenpilot-hook preview [--deepseek] < task.txt
    tokenpilot-hook run [--deepseek] < task.txt
    预览只输出文本。run 将正文交给 codex exec。--deepseek 允许向 DeepSeek 发送候选行并按量计费。
    """)
  exit(0)
}
if action == "authorize" {
  do {
    _ = try Vault.read()
    exit(0)
  } catch { exit(1) }
}
if action == "status" {
  do {
    let data = try ActivityStore.local.read()
    let live = Integration.current.receivedEvents(data)
    let state =
      Integration.current.installed ? ("已安装 · 当前配置收到 " + String(live.count) + "/3 项事件") : "未安装"
    print("TokenPilot · " + state)
    if Integration.current.installed {
      for name in hookEvents { print((live.contains(name) ? "已触发   " : "待验证   ") + name) }
    }
    for days in [1, 7] {
      let counts = PeriodReport(days: days, activity: data, pairs: []).counts
      let ds = counts.assisted ?? Assisted()
      print(
        (days == 1 ? "今日" : "近 7 天")
          + " · 压缩 \(counts.reduced.calls) 次，折叠 \(counts.reduced.lines) 行，减少 \(counts.reduced.savedBytes) 字节，预计少输入 \(counts.reduced.estimated) tokens，拦截重复读取 \(counts.skipped) 次，暂停 \(counts.pauses) 次 · DeepSeek 回执 \(ds.replies) 次，复用 \(ds.reused) 次，采用 \(ds.adopted) 次，实耗 \(ds.tokens) tokens"
      )
    }
    exit(0)
  } catch {
    FileHandle.standardError.write(Data("无法读取本机活动记录。\n".utf8))
    exit(1)
  }
}
if action == "install" || action == "uninstall" {
  do {
    guard let source = Bundle.main.executableURL else { throw PilotError("找不到本地程序") }
    try Integration.current.set(enabled: action == "install", source: source)
    print(
      action == "install"
        ? "已写入 ~/.codex/hooks.json。重启 Codex，在 /hooks 中检查并信任 TokenPilot。" : "已移除配置，请重启 Codex。")
    exit(0)
  } catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
  }
}
guard action == "codex" else { respond([:]) }
do {
  guard let data = try FileHandle.standardInput.read(upToCount: 16_777_216) else { respond([:]) }
  var body = data
  while body.count < 16_777_216, let part = try FileHandle.standardInput.read(upToCount: 65536),
    !part.isEmpty
  { body.append(part) }
  guard body.count < 16_777_216, let input = try JSONSerialization.jsonObject(with: body) as? Map
  else { respond([:]) }
  var pending: PendingLog?
  let output = try GuardEngine(store: .local).handle(input) { pending = $0 }
  if let pending { respond(try await pending.complete(store: .local)) }
  respond(output)
} catch { respond([:]) }
