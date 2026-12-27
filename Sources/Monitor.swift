import Foundation

typealias Map = [String: Any]
func number(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: "en_US"))) }
func brief(_ n: Int) -> String {
  if n >= 1_000_000 { return String(format: "%.2fM", Double(n) / 1_000_000) }
  return n >= 1000 ? String(format: "%.1fK", Double(n) / 1000) : String(n)
}
extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  func replace(_ pattern: String, _ replacement: String) -> String {
    replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
  }
  var masked: String {
    replace(
      #"(?s)-----BEGIN [A-Z ]*PRIVATE KEY-----.*?-----END [A-Z ]*PRIVATE KEY-----"#, "[私钥已隐藏]"
    )
    .replace(
      #"(?i)\b(sk-[a-z0-9_-]{12,}|gh[pousr]_[\w-]{16,}|github_pat_[\w-]{12,}|AKIA[A-Z0-9]{16}|eyJ[\w-]+\.[\w-]+\.[\w-]+)\b"#,
      "[密钥已隐藏]"
    )
    .replace(
      #"(?i)((?:authorization|cookie|password|passwd|api[ _-]?key|access[ _-]?token|secret|密码|密钥)["']?\s*[:=：]\s*).*"#,
      "$1[已隐藏]"
    )
    .replace(#"(?i)bearer\s+\S+"#, "Bearer [已隐藏]")
    .replace(#"/Users/[^/\s]+"#, "/Users/…")
  }
  var estimate: Int {
    var a = 0
    var b = 0
    for s in unicodeScalars { if s.isASCII { a += 1 } else { b += 1 } }
    return Int(ceil(Double(a) / 3.5 + Double(b) * 0.78))
  }
  var cleaned: String {
    var lines = [String]()
    var last = ""
    var run = 0
    var empty = 0
    func flush() { if run > 1 { lines.append("〔相同日志共 \(run) 次〕") } }
    for l in masked.components(separatedBy: "\n") {
      let s = l.trimmed
      empty = s.isEmpty ? empty + 1 : 0
      if empty > 2 { continue }
      let log =
        s.range(
          of:
            #"(?i)^(?:\[?\d{4}-\d\d-\d\d|\[?(?:info|debug|trace|warn|error|fatal)\b|at [\w.]+\()"#,
          options: .regularExpression) != nil
      if log && last == l {
        run += 1
        continue
      }
      flush()
      run = 1
      last = l
      lines.append(l)
    }
    flush()
    return lines.joined(separator: "\n").trimmed
  }
}
struct Usage {
  var input = 0, cached = 0, output = 0
  init(_ o: Map = [:]) {
    input = o["input_tokens"] as? Int ?? 0
    cached = o["cached_input_tokens"] as? Int ?? 0
    output = o["output_tokens"] as? Int ?? 0
  }
  var total: Int { input + output }
  static func + (a: Self, b: Self) -> Self {
    var r = a
    r.input += b.input
    r.cached += b.cached
    r.output += b.output
    return r
  }
  func delta(from old: Self) -> Self {
    if total < old.total { return self }
    var r = self
    r.input = max(0, input - old.input)
    r.cached = max(0, cached - old.cached)
    r.output = max(0, output - old.output)
    return r
  }
}
struct Turn: Identifiable {
  let id: String, file: URL, start: Date
  var updated: Date, model = "Codex", status = "进行中", tokens = Usage(), calls = 0, tools = 0,
    issues = [String]()
  var category: Int?
  var active: Bool { status == "进行中" && Date().timeIntervalSince(updated) < 1800 }
  var label: String { status == "进行中" && !active ? "未结束" : status }
  var short: String { String(id.suffix(6)).uppercased() }
}
struct WindowLimit: Identifiable {
  var minutes: Int, used: Double, reset: Date, date: Date
  var id: Int { minutes }
  var title: String {
    minutes == 43200
      ? "30 天" : minutes == 10080 ? "每周" : minutes % 60 == 0 ? "\(minutes/60) 小时" : "\(minutes) 分钟"
  }
}
struct Report {
  var turns = [Turn](), limits = [WindowLimit](), files = 0, errors = 0
  func stats(_ days: Int) -> Usage {
    let cal = Calendar.current
    let first = cal.date(byAdding: .day, value: 1 - days, to: cal.startOfDay(for: Date()))!
    return turns.filter { $0.start >= first }.reduce(Usage()) { $0 + $1.tokens }
  }
}
struct Forecast {
  let range: String, detail: String, model: String, effort: String
  static func category(_ text: String) -> Int {
    let n = text.estimate
    let hard =
      n > 5000
      || text.range(
        of: #"(?i)重构|架构|并发|死锁|性能|多模块|跨库|迁移|排查|报错|异常|调试|故障|审查|debug|refactor|architect"#,
        options: .regularExpression) != nil
    let medium =
      n > 850 || text.range(of: #"代码|测试|实现|整理|修复|开发|编写|分析|程序"#, options: .regularExpression) != nil
    return hard ? 2 : medium ? 1 : 0
  }
  init(_ text: String, turns: [Turn], context: Int = 0) {
    let n = text.estimate
    let category = Self.category(text)
    let hard = category == 2
    let medium = category == 1
    model = hard ? DeepSeek.pro : DeepSeek.flash
    effort = hard ? "high" : medium ? "low" : "关闭"
    let history = turns.filter {
      $0.status == "已完成" && $0.category == category && $0.tokens.total > 0
    }.prefix(60).map {
      $0.tokens.total
    }.sorted()
    let low = max(n, hard ? 12000 : medium ? 4000 : 800)
    let high = max(n * 3, hard ? 100000 : medium ? 35000 : 9000)
    if history.count >= 5 {
      let l = history[history.count / 4]
      let h = history[history.count * 3 / 4]
      range =
        brief(max(n, (low + l) / 2) + context) + " – " + brief(max(n * 2, (high + h) / 2) + context)
      detail = "结合近期 \(history.count) 个同类任务的四分位数，按复杂度粗估"
    } else {
      range = brief(low + context) + " – " + brief(high + context)
      detail = "同类历史不足 5 个任务，使用复杂度规则粗估"
    }
  }
}
private func eventText(_ p: Map) -> String {
  (p["content"] as? [Map] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n")
    .trimmed
}
// Read complete records only. The caller retains the offset of a partially appended line.
private func lines(_ url: URL, from: Int64, consume: (Map) -> Void) throws -> Int64 {
  let file = try FileHandle(forReadingFrom: url)
  defer { try? file.close() }
  try file.seek(toOffset: UInt64(from))
  var offset = from
  var data = Data()
  while let part = try file.read(upToCount: 524288), !part.isEmpty {
    data.append(part)
    var start = data.startIndex
    while let end = data[start...].firstIndex(of: 10) {
      let line = data[start..<end]
      if let o = try? JSONSerialization.jsonObject(with: line) as? Map { consume(o) }
      offset += Int64(end - start + 1)
      start = end + 1
    }
    data = Data(data[start...])
  }
  return offset
}
private final class Log {
  let file: URL
  var offset: Int64 = 0, turns = [Turn](), limits = [Int: WindowLimit](), previous = Usage(),
    modern = false
  var seen = Set<String>(), last = "", streak = 0, repeats = [Int: Int](), failures = [Int: Int]()
  init(_ file: URL) { self.file = file }
  func begin(_ id: String, _ date: Date) {
    if turns.last?.id == id { return }
    turns.append(Turn(id: id, file: file, start: date, updated: date))
    streak = 0
    last = ""
    repeats.removeAll()
    failures.removeAll()
  }
  func addIssue(_ reason: String, _ index: Int) {
    if !turns[index].issues.contains(reason) { turns[index].issues.append(reason) }
  }
  func apply(_ row: Map, _ formatter: ISO8601DateFormatter) {
    guard let type = row["type"] as? String, let p = row["payload"] as? Map,
      let stamp = row["timestamp"] as? String,
      let date = formatter.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp)
    else { return }
    let kind = p["type"] as? String ?? ""
    let id = p["turn_id"] as? String ?? file.lastPathComponent
    if type == "event_msg" && kind == "task_started" { begin(id, date) }
    if type == "turn_context" && (turns.isEmpty || p["turn_id"] != nil && turns.last?.id != id) {
      begin(id, date)
    }
    if turns.isEmpty && (type == "token_usage_record" || kind == "token_count") { begin(id, date) }
    guard !turns.isEmpty else { return }
    let i = turns.count - 1
    if type == "response_item" && kind == "message" && p["role"] as? String == "user" {
      let body = eventText(p)
      if !body.isEmpty && !body.hasPrefix("<environment_context>") && !body.hasPrefix("# AGENTS.md")
      {
        turns[i].category = Forecast.category(body)
      }
    }
    if type == "turn_context" { turns[i].model = p["model"] as? String ?? "Codex" }
    if type == "token_usage_record", let u = p["usage"] as? Map {
      if let rid = p["response_id"] as? String, !rid.isEmpty, !seen.insert(rid).inserted { return }
      modern = true
      turns[i].tokens = turns[i].tokens + Usage(u)
      turns[i].calls += 1
      turns[i].model = p["model"] as? String ?? turns[i].model
    }
    if type == "event_msg" && kind == "token_count" {
      if !modern, let info = p["info"] as? Map, let u = info["total_token_usage"] as? Map {
        let total = Usage(u)
        let diff = total.delta(from: previous)
        previous = total
        if diff.total > 0 {
          turns[i].tokens = turns[i].tokens + diff
          turns[i].calls += 1
        }
      }
      if let r = p["rate_limits"] as? Map, (r["limit_id"] as? String ?? "codex") == "codex" {
        for name in ["primary", "secondary"] {
          guard let w = r[name] as? Map, let m = w["window_minutes"] as? Int,
            let used = w["used_percent"] as? Double, let reset = w["resets_at"] as? Double
          else { continue }
          limits[m] = WindowLimit(
            minutes: m, used: used, reset: Date(timeIntervalSince1970: reset), date: date)
        }
      }
    }
    if type == "event_msg" && ["task_complete", "turn_aborted", "turn_complete"].contains(kind) {
      turns[i].status = kind == "turn_aborted" ? "已中断" : "已完成"
    }
    if type == "response_item" && ["function_call", "custom_tool_call"].contains(kind) {
      turns[i].tools += 1
      let name = p["name"] as? String ?? "tool"
      let raw = (p["input"] as? String ?? p["arguments"] as? String ?? "").trimmed
      let key = (name + ":" + raw).hashValue
      if !raw.isEmpty {
        repeats[key, default: 0] += 1
        if String(key) == last {
          streak += 1
        } else {
          last = String(key)
          streak = 1
        }
        if streak >= 3 { addIssue("连续 3 次相同工具请求", i) }
        if repeats[key] == 5 { addIssue("同一操作累计 5 次", i) }
      }
    }
    if type == "response_item"
      && ["function_call_output", "custom_tool_call_output"].contains(kind),
      let raw = p["output"] as? String
    {
      let sample = String(raw.prefix(5000))
      if let error = sample.components(separatedBy: "\n").first(where: {
        $0.range(
          of: #"(?i)error:|exception:|exit code [1-9]|failed:|失败："#, options: .regularExpression)
          != nil
      }) {
        let k = String(error.prefix(180)).hashValue
        failures[k, default: 0] += 1
        if failures[k] == 3 { addIssue("相同错误出现 3 次", i) }
      }
    }
    turns[i].updated = date
  }
}
actor Monitor {
  private var logs = [URL: Log]()
  let root: URL
  init(
    root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      ".codex/sessions")
  ) { self.root = root }
  func scan() -> Report {
    var r = Report()
    var found = Set<URL>()
    var windows = [Int: WindowLimit]()
    let fmt = ISO8601DateFormatter()
    fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let keys: [URLResourceKey] = [
      .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey, .isRegularFileKey,
    ]
    guard
      let iter = FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)
    else {
      r.errors = 1
      return r
    }
    for case let file as URL in iter where file.pathExtension == "jsonl" {
      guard let meta = try? file.resourceValues(forKeys: Set(keys)), meta.isRegularFile == true,
        meta.isSymbolicLink != true,
        let modified = meta.contentModificationDate, modified.timeIntervalSinceNow > -30 * 86400
      else { continue }
      found.insert(file)
      let size = Int64(meta.fileSize ?? 0)
      if let old = logs[file], old.offset > size { logs[file] = nil }
      let log = logs[file] ?? Log(file)
      if size > log.offset {
        do { log.offset = try lines(file, from: log.offset) { log.apply($0, fmt) } } catch {
          r.errors += 1
          logs[file] = nil
          continue
        }
      }
      logs[file] = log
      if !log.turns.isEmpty && log.turns.allSatisfy({ $0.model == "codex-auto-review" }) {
        continue
      }
      for (m, w) in log.limits where w.reset > Date() && (windows[m]?.date ?? .distantPast) < w.date
      { windows[m] = w }
      r.turns += log.turns.filter { $0.model != "codex-auto-review" }
    }
    logs = logs.filter { found.contains($0.key) }
    r.files = Set(r.turns.map(\.file)).count
    r.limits = windows.values.sorted { $0.minutes < $1.minutes }
    r.turns.sort { $0.start > $1.start }
    return r
  }
  func handoff(_ file: URL) throws -> String {
    var text = ""
    _ = try lines(file, from: 0) { row in
      guard row["type"] as? String == "response_item", let p = row["payload"] as? Map,
        p["type"] as? String == "message",
        let role = p["role"] as? String, ["assistant", "user"].contains(role)
      else { return }
      let body = eventText(p)
      guard !body.isEmpty, !body.hasPrefix("<environment_context>"), !body.hasPrefix("# AGENTS.md")
      else { return }
      text += (role == "assistant" ? "\n\n助手：" : "\n\n用户：") + String(body.prefix(10000))
      if text.count > 40000 { text = String(text.suffix(40000)) }
    }
    if text.isEmpty { throw PilotError("没有可提取的对话文本。") }
    return text.trimmed.masked
  }
}
