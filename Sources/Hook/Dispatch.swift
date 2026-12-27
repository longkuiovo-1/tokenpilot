import Foundation

// CLI users may scope their own key to one process. Never forward it to the launched Codex.
func assistantKey() throws -> String {
  if let value = ProcessInfo.processInfo.environment["DEEPSEEK_API_KEY"], !value.isEmpty {
    return value
  }
  return try Vault.read(interactive: false)
}

struct PendingLog {
  let file: ApprovedLog
  let generation: UUID
  let key: String
  let selection: Selection

  func complete(store: ActivityStore) async throws -> Map {
    let current = try store.read()
    guard current.approvedLog == file, current.foldLogs != false,
      current.sessions[key]?.generation == generation
    else { return [:] }
    let reply: Reply?
    var reason = "未通过筛选，保留原文"
    do {
      let token = try assistantKey()
      reply = try await selection.select(token: token)
    } catch {
      reply = nil
      reason = error is PilotError ? error.localizedDescription : "网络或超时，保留原文"
    }
    let saved = reply.flatMap(selection.decision)
    let proposed = selection.reuse(saved)
    return try store.update { data in
      var reduction = 0
      var output: Map = [:]
      if let text = proposed, data.sessions[key]?.generation == generation, data.foldLogs != false,
        data.approvedLog == file
      {
        data.logSelection = saved
        reduction = selection.source.estimate - text.estimate
        reason = "日志已筛选，预计少输入 " + number(reduction) + " tokens"
        output = ["continue": false, "stopReason": text]
      }
      let bytes =
        reduction > 0
        ? selection.source.utf8.count - (proposed?.utf8.count ?? selection.source.utf8.count) : 0
      data.noteAssist(key, reply: reply, reduction: reduction, bytes: bytes, message: reason)
      return output
    }
  }
}

func diagnostic(_ message: String) {
  FileHandle.standardError.write(Data((message + "\n").utf8))
}

// Keep the prompt out of argv. Only the chosen text goes to Codex, over stdin.
func submit(_ args: [String]) async throws -> Int32 {
  guard args.count == 1 || Array(args.dropFirst()) == ["--deepseek"] else {
    throw PilotError("用法：tokenpilot-hook run|preview [--deepseek] < task.txt")
  }
  var input = Data()
  while input.count <= 320_000, let part = try FileHandle.standardInput.read(upToCount: 65_536),
    !part.isEmpty
  {
    input.append(part)
  }
  guard input.count <= 320_000, let raw = String(data: input, encoding: .utf8)?.trimmed,
    !raw.isEmpty
  else {
    throw PilotError("请输入有效的 UTF-8 任务，最长 320 KB。")
  }
  let store = ActivityStore.local
  let rawMode = raw.requiresVerbatim
  var text = rawMode || raw.masked != raw ? raw : LogReduction(raw)?.output ?? raw
  let cached = try? JSONDecoder().decode([[Int]].self, from: Data(contentsOf: store.history))
  let forecast = Forecast(
    raw, history: cached?.count == 3 ? cached?[Forecast.category(raw)] ?? [] : [])
  diagnostic("TokenPilot · 正文约 \(raw.estimate) · 整轮预估 \(forecast.range) tokens")
  if args.contains("--deepseek") && !rawMode {
    if let selection = Selection(text, log: false) {
      let cached = try store.read().taskSelection
      let reply: Reply?
      let chosen: String?
      let saved: SavedSelection?
      if let text = selection.reuse(cached) {
        chosen = text
        saved = nil
        reply = nil
      } else {
        let token = try assistantKey()
        let result = try await selection.select(token: token)
        reply = result
        saved = selection.decision(result)
        chosen = selection.reuse(saved)
      }
      let diff = text.estimate - (chosen ?? text).estimate
      let reason = chosen == nil ? "未采用，保留本地版本" : "已采用，预计少输入 \(diff) tokens"
      let cost = reply.map { "实耗 \($0.receipt.total) tokens" } ?? "本地复用，未请求 API"
      diagnostic("DeepSeek Flash · " + cost + " · " + reason)
      let preview = args[0] == "preview"
      let bytes = text.utf8.count - (chosen ?? text).utf8.count
      try store.update {
        if let saved, chosen != nil { $0.taskSelection = saved }
        $0.noteAssist(
          "CLI", reply: reply, reduction: preview ? 0 : diff, bytes: preview ? 0 : bytes,
          reused: reply == nil,
          message: preview ? "仅预览，未提交" : reason)
      }
      if let chosen { text = chosen }
    } else {
      diagnostic("DeepSeek · 跳过短文本、敏感内容或缺少候选行的任务")
    }
  }
  diagnostic("交付正文约 \(text.estimate) tokens，估算不代表会员扣费")
  if args[0] == "preview" {
    print(text)
    return 0
  }
  let task = Process()
  let pipe = Pipe()
  task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  task.arguments = ["codex", "exec", "-"]
  var env = ProcessInfo.processInfo.environment
  env.removeValue(forKey: "DEEPSEEK_API_KEY")
  task.environment = env
  task.standardInput = pipe
  let handle = pipe.fileHandleForWriting
  guard fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
    throw PilotError("无法建立 Codex 输入管道。")
  }
  try task.run()
  defer { try? handle.close() }
  try handle.write(contentsOf: Data(text.utf8))
  try handle.close()
  task.waitUntilExit()
  return task.terminationStatus
}
