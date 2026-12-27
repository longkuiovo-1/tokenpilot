import Foundation

// An unavailable assistant must not break unrelated client commands.
func respond(_ value: Map) -> Never {
  let data = (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8)
  FileHandle.standardOutput.write(data + Data([10]))
  exit(0)
}
let action = CommandLine.arguments.dropFirst().first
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
      print(
        (days == 1 ? "今日" : "近 7 天")
          + " · 压缩 \(counts.reduced.calls) 次，折叠 \(counts.reduced.lines) 行，减少 \(counts.reduced.savedBytes) 字节，预计少输入 \(counts.reduced.estimated) tokens，拦截重复读取 \(counts.skipped) 次，暂停 \(counts.pauses) 次"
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
  respond(try GuardEngine(store: .local).handle(input))
} catch { respond([:]) }
