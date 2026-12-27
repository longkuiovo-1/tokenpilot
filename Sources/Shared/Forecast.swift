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
  init(_ text: String, history: [Int], context: Int = 0) {
    let n = text.estimate
    let category = Self.category(text)
    let hard = category == 2
    let medium = category == 1
    model = hard ? ModelID.pro : ModelID.flash
    effort = hard ? "high" : medium ? "low" : "关闭"
    let history = history.sorted()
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

enum ModelID {
  static let flash = "deepseek-flash", pro = "deepseek-v4-pro"
}
