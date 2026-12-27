import Foundation

// An unavailable assistant must not break unrelated client commands.
func respond(_ value: Map) -> Never {
  let data = (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8)
  FileHandle.standardOutput.write(data + Data([10]))
  exit(0)
}
let action = CommandLine.arguments.dropFirst().first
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
