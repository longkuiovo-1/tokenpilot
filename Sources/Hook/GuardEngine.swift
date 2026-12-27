import Foundation

struct GuardEngine {
  var store: ActivityStore
  var waitSeconds: TimeInterval = 60

  func deny(_ reason: String) -> Map {
    [
      "hookSpecificOutput": [
        "hookEventName": "PreToolUse", "permissionDecision": "deny",
        "permissionDecisionReason": reason,
      ], "systemMessage": reason,
    ]
  }
  // Only recognize unambiguous full-file cat commands. Never execute or expand shell syntax.
  static func fileStamp(_ name: String, _ args: Map, cwd: String) -> (
    key: String, stamp: String, size: Int
  )? {
    guard name == "Bash", let cmd = args["command"] as? String,
      cmd.range(
        of: #"^(?:/bin/)?cat[ \t]+(?:--[ \t]+)?[./a-zA-Z0-9_][./a-zA-Z0-9_-]*$"#,
        options: .regularExpression) != nil,
      let last = cmd.split(whereSeparator: { $0.isWhitespace }).last
    else { return nil }
    let path = String(last)
    guard !path.isEmpty, !path.contains("\u{0}"), cwd.hasPrefix("/") else { return nil }
    let dir = URL(fileURLWithPath: cwd, isDirectory: true).standardizedFileURL
      .resolvingSymlinksInPath()
    let url = URL(fileURLWithPath: path, relativeTo: dir).standardizedFileURL
      .resolvingSymlinksInPath()
    guard url.path.hasPrefix(dir.path + "/"),
      let attr = try? FileManager.default.attributesOfItem(atPath: url.path),
      attr[.type] as? FileAttributeType == .typeRegular,
      let size = attr[.size] as? Int, size >= 512,
      let modified = attr[.modificationDate] as? Date,
      let inode = attr[.systemFileNumber] as? NSNumber
    else { return nil }
    return (
      fingerprint(url.path), "\(inode)-\(modified.timeIntervalSince1970.bitPattern)-\(size)", size
    )
  }
  static func outcome(_ p: Map, fileSize: Int?) -> (failed: Bool, known: Bool, signature: String) {
    let response = p["tool_response"]
    let body = response as? Map ?? [:]
    let raw =
      response as? String ?? body["stderr"] as? String ?? body["error"] as? String ?? p["error"]
      as? String ?? ""
    let code = body["exit_code"] as? Int ?? body["exitCode"] as? Int ?? body["exit_status"] as? Int
    // Codex can return just the raw shell output. Never cache a short or truncated read.
    let complete = (response as? String)?.utf8.count == fileSize && fileSize != nil
    let header = String(raw.prefix(600)).components(separatedBy: "\nOutput:").first ?? ""
    let failed =
      (code ?? 0) != 0 || body["is_error"] as? Bool == true || body["isError"] as? Bool == true
      || (body["error"] != nil && !(body["error"] is NSNull) && (body["error"] as? String) != "")
      || header.range(
        of:
          #"(?im)^(?:process exited with code [1-9]|exit code[: ]+[1-9]|error:|permission denied|cat: .*no such file)"#,
        options: .regularExpression) != nil
    let text = String(raw.prefix(1000)).replace(#"(?im)^(?:chunk id:|wall time:).*\n"#, "")
    return (
      failed,
      complete || (code == 0 && body["truncated"] as? Bool != true),
      fingerprint(String(code ?? 0) + "|" + text)
    )
  }
  func handle(_ p: Map) throws -> Map {
    guard let event = p["hook_event_name"] as? String, hookEvents.contains(event),
      let session = p["session_id"] as? String, !session.isEmpty
    else { return [:] }
    let owner = fingerprint(session + "|" + (p["agent_id"] as? String ?? ""))
    let key = fingerprint(owner + "|" + (p["turn_id"] as? String ?? ""))
    if event == "UserPromptSubmit" {
      guard let prompt = p["prompt"] as? String else { return [:] }
      let cached = (try? JSONDecoder().decode([[Int]].self, from: Data(contentsOf: store.history)))
      let category = Forecast.category(prompt)
      let samples = (cached?.count == 3 ? cached?[category] : nil) ?? []
      let forecast = Forecast(prompt, history: samples)
      let message =
        "TokenPilot · 输入约 " + brief(prompt.estimate) + " · 整轮粗估 " + forecast.range
        + " tokens · 可选 DeepSeek " + (forecast.model == ModelID.pro ? "Pro" : "Flash") + " / "
        + forecast.effort
      try store.update { db in
        db.sessions = db.sessions.filter { $0.value.owner != owner }
        db.sessions[key] = Run(owner: owner)
        db.record(key, message) { $0.prompts += 1 }
      }
      return ["systemMessage": message]
    }
    guard let name = p["tool_name"] as? String, let args = p["tool_input"] as? Map else {
      return [:]
    }
    let before = event == "PreToolUse"
    let cwd = args["workdir"] as? String ?? args["cwd"] as? String ?? p["cwd"] as? String ?? ""
    let file = Self.fileStamp(name, args, cwd: cwd)
    let callID = p["tool_use_id"] as? String ?? p["tool_call_id"] as? String
    let call = fingerprint(
      name + cwd
        + String(
          decoding: try JSONSerialization.data(withJSONObject: args, options: .sortedKeys),
          as: UTF8.self))
    let pendingKey = fingerprint(callID ?? call)
    let status = Self.outcome(p, fileSize: file?.size)
    let paused = "TokenPilot 已暂停重复操作。请在「自动保护」恢复，或提交新的任务。"
    var waiting: UUID?
    let output: Map = try store.update { db in
      var run = db.sessions[key] ?? Run(owner: owner)
      defer {
        run.touched = Date()
        db.sessions[key] = run
      }
      if before {
        if !db.stopLoops { run.paused = nil }
        if run.paused != nil {
          if run.waited { return deny(paused) }
          run.waited = true
          waiting = run.generation
          return [:]
        }
        if let file, db.preventReads, run.seen[file.key] == file.stamp {
          run.repeats = run.retry == call ? run.repeats + 1 : 1
          run.retry = call
          db.record(key, "拦截未变文件的重复读取") {
            $0.skipped += 1
            $0.bytes += file.size
          }
          if db.stopLoops && run.repeats >= 3 {
            run.paused = "同一读取被拦截 3 次"
            db.record(key, "重复读取循环，已暂停") { $0.pauses += 1 }
            return deny(paused)
          }
          return deny("TokenPilot：本轮已成功读取相同范围，文件未变。请复用已有内容或缩小读取范围。")
        }
        run.retry = ""
        run.repeats = 0
        if let file {
          if run.pending.count >= 100 { run.pending.removeAll() }
          run.pending[pendingKey] = file.key + file.stamp
        }
        return [:]
      }
      let pending = run.pending.removeValue(forKey: pendingKey)
      if !status.failed, status.known, let file, pending == file.key + file.stamp {
        if run.seen.count >= 256 { run.seen.removeAll() }
        run.seen[file.key] = file.stamp
      }
      if status.failed {
        let signature = call + status.signature
        run.failures = run.lastFailure == signature ? run.failures + 1 : 1
        run.lastFailure = signature
        if db.stopLoops && run.failures >= 3 && run.paused == nil {
          run.paused = "同一工具连续 3 次返回相同错误"
          db.record(key, "同一工具连续失败 3 次，已暂停") { $0.pauses += 1 }
          return ["systemMessage": paused]
        }
      } else {
        run.failures = 0
        run.lastFailure = ""
      }
      return [:]
    }
    guard let generation = waiting else { return output }
    // Never hold the store lock while the user decides. An old pending call cannot run in a new turn.
    let deadline = ProcessInfo.processInfo.systemUptime + waitSeconds
    while ProcessInfo.processInfo.systemUptime < deadline {
      Thread.sleep(forTimeInterval: 0.35)
      guard let current = try store.read().sessions[key], current.generation == generation else {
        break
      }
      if current.paused == nil { return [:] }
    }
    return deny(paused)
  }
}
