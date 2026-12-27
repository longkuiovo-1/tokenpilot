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
  static func outcome(_ p: Map, file: ReadRequest?) -> (
    failed: Bool, known: Bool, signature: String
  ) {
    let response = p["tool_response"]
    let body = response as? Map ?? [:]
    let raw =
      response as? String ?? body["stderr"] as? String ?? body["error"] as? String ?? p["error"]
      as? String ?? ""
    let code = body["exit_code"] as? Int ?? body["exitCode"] as? Int ?? body["exit_status"] as? Int
    // Codex can return just the raw shell output. Never cache a short or truncated read.
    let complete = file?.complete(raw) == true && response is String
    let header = String(raw.prefix(600)).components(separatedBy: "\nOutput:").first ?? ""
    let failed =
      (code ?? 0) != 0 || body["is_error"] as? Bool == true || body["isError"] as? Bool == true
      || (body["error"] != nil && !(body["error"] is NSNull) && (body["error"] as? String) != "")
      || (!complete
        && header.range(
          of:
            #"(?im)^(?:process exited with code [1-9]|exit code[: ]+[1-9]|error:|permission denied|cat: .*no such file)"#,
          options: .regularExpression) != nil)
    let text = String(raw.prefix(1000)).replace(#"(?im)^(?:chunk id:|wall time:).*\n"#, "")
    return (
      failed,
      complete || (code == 0 && body["truncated"] as? Bool != true),
      fingerprint(String(code ?? 0) + "|" + text)
    )
  }
  func handle(_ p: Map, schedule: ((PendingLog) -> Void)? = nil) throws -> Map {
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
      let preserve = prompt.requiresVerbatim
      let input = prompt.estimate
      let message =
        "TokenPilot · 输入约 " + brief(input) + " · 整轮粗估 " + forecast.range
        + " tokens · 可选 DeepSeek " + (forecast.model == ModelID.pro ? "Pro" : "Flash") + " / "
        + forecast.effort
      return try store.update { db -> Map in
        db.received(event)
        if let limit = db.promptLimit, limit > 0, input > limit {
          let reason =
            "TokenPilot 已拦截本次提交。正文约 " + number(input) + " tokens，超过设置的 " + number(limit)
            + "。可改为让 Codex 读取本地日志文件，或调整「自动保护」中的输入上限。"
          db.record(key, reason) {
            $0.prompts += 1
            $0.overLimit = ($0.overLimit ?? 0) + 1
          }
          return ["decision": "block", "reason": reason]
        }
        db.sessions = db.sessions.filter { $0.value.owner != owner }
        db.sessions[key] = Run(preserve: preserve, owner: owner)
        let notice = message + (preserve ? " · 本轮保留原文" : "")
        db.record(key, notice) { $0.prompts += 1 }
        return ["systemMessage": notice]
      }
    }
    guard let name = p["tool_name"] as? String, let args = p["tool_input"] as? Map else {
      return [:]
    }
    let before = event == "PreToolUse"
    let cwd = args["workdir"] as? String ?? args["cwd"] as? String ?? p["cwd"] as? String ?? ""
    let file = ReadRequest(name, args, cwd: cwd)
    let callID = p["tool_use_id"] as? String ?? p["tool_call_id"] as? String
    let call = fingerprint(
      name + cwd
        + String(
          decoding: try JSONSerialization.data(withJSONObject: args, options: .sortedKeys),
          as: UTF8.self))
    let pendingKey = fingerprint(callID ?? call)
    let status = Self.outcome(p, file: file)
    let paused = "TokenPilot 已暂停重复操作。请在「自动保护」恢复，或提交新的任务。"
    var waiting: UUID?
    let output: Map = try store.update { db in
      db.received(event)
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
        if let file, db.preventReads, run.preserve != true, run.seen[file.key] == file.stamp {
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
          return deny("TokenPilot：文件未变，复用本轮已有输出或缩小范围。")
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
        let raw = p["tool_response"] as? String
        run.failures = 0
        run.lastFailure = ""
        if (raw?.utf8.count ?? file.size) >= 512 {
          if run.seen.count >= 256 { run.seen.removeAll() }
          run.seen[file.key] = file.stamp
        }
        if run.preserve == false, db.foldLogs != false, let raw, let cut = LogReduction(raw) {
          let count = cut.counts
          db.record(
            key,
            "自动折叠 " + number(count.lines) + " 行重复日志 · 约少 " + number(count.estimated) + " tokens"
          ) { $0.addReduction(count) }
          return ["continue": false, "stopReason": cut.output]
        }
        if let schedule, let raw, run.preserve == false, db.foldLogs != false, run.assisted != true,
          let permitted = db.approvedLog, permitted == ApprovedLog(file.url),
          let selection = Selection(raw, log: true)
        {
          if let text = selection.reuse(db.logSelection) {
            run.assisted = true
            db.noteAssist(
              key, reply: nil, reduction: raw.estimate - text.estimate,
              bytes: raw.utf8.count - text.utf8.count, reused: true, message: "日志已筛选")
            return ["continue": false, "stopReason": text]
          }
          guard (db.daily[ActivityData.day(Date())]?.assisted?.attempts ?? 0) < 6 else {
            return [:]
          }
          run.assisted = true
          db.record(key, "已选日志 · 请求 DeepSeek 筛选") { $0.track(Assisted(attempts: 1)) }
          schedule(
            PendingLog(file: permitted, generation: run.generation, key: key, selection: selection))
        }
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

extension String {
  var requiresVerbatim: Bool {
    range(
      of:
        #"(?i)\[TP:RAW\]|不要(?:压缩|折叠|去重)|逐行原样|原始日志|原封不动|完整原文|逐行输出|不要删减|verbatim|uncompressed|raw logs?"#,
      options: .regularExpression) != nil
  }
}
