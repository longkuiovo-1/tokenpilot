import Foundation

enum HookStatus: String {
  case ready = "已就绪"
  case disabled = "已停用"
  case review = "待信任"
  case missing = "未加载"
  case unknown = "未确认"

  static var launcher: URL {
    Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Codex.command")
  }

  static func parse(_ result: Map, integration: Integration) -> [String: HookStatus]? {
    guard let rows = (result["data"] as? [Map])?.first?["hooks"] as? [Map] else { return nil }
    var statuses = [String: HookStatus]()
    for event in hookEvents {
      let row = rows.first {
        ($0["eventName"] as? String)?.lowercased() == event.lowercased()
          && $0["command"] as? String == integration.command
          && $0["sourcePath"] as? String == integration.config.path
      }
      guard let row else {
        statuses[event] = .missing
        continue
      }
      if row["enabled"] as? Bool == false {
        statuses[event] = .disabled
        continue
      }
      switch row["trustStatus"] as? String {
      case "trusted", "managed": statuses[event] = .ready
      case "untrusted", "modified": statuses[event] = .review
      default: statuses[event] = .unknown
      }
    }
    return statuses
  }

  // Only initialize and query the local CLI. Never create a thread or approve a hook.
  static func inspect() throws -> [String: HookStatus]? {
    let process = Process()
    let input = Pipe()
    let output = Pipe()
    process.executableURL = launcher
    process.arguments = ["status"]
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    // An unavailable CLI can close stdin before the first write. Return an error instead of SIGPIPE.
    guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
      return nil
    }
    try process.run()
    defer {
      try? input.fileHandleForWriting.close()
      if process.isRunning { process.terminate() }
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + 6) {
      if process.isRunning { process.terminate() }
    }
    func send(_ method: String, _ params: Map, _ id: Int? = nil) throws {
      var request: Map = ["method": method, "params": params]
      if let id { request["id"] = id }
      try input.fileHandleForWriting.write(
        contentsOf: JSONSerialization.data(withJSONObject: request) + Data([10]))
    }
    try send(
      "initialize",
      [
        "clientInfo": ["name": "TokenPilot", "version": "1"],
        "capabilities": ["experimentalApi": true],
      ], 1)
    var buffer = Data()
    while true {
      let data = output.fileHandleForReading.availableData
      if data.isEmpty { return nil }
      buffer.append(data)
      if buffer.count > 2_000_000 { return nil }
      while let end = buffer.firstIndex(of: 10) {
        let line = buffer[..<end]
        buffer.removeSubrange(...end)
        guard let msg = try JSONSerialization.jsonObject(with: line) as? Map,
          let id = msg["id"] as? Int
        else { continue }
        guard let result = msg["result"] as? Map else { return nil }
        if id == 1 {
          try send("initialized", [:])
          try send("hooks/list", ["cwds": [ActivityStore.local.root.path]], 2)
        } else if id == 2 {
          return parse(result, integration: .current)
        }
      }
    }
  }
}
