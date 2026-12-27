import Foundation

struct Optimization {
  let original: String
  let text: String
  var saved: Int { original.estimate - text.estimate }
  init(_ source: String) {
    original = source.masked.trimmed
    let reduced = source.cleaned
    text = reduced.estimate < original.estimate ? reduced : original
  }
  var advice: String {
    if saved > 0 { return "本地可减少约 " + number(saved) + " tokens，建议先用本地结果。" }
    return original.estimate < 300 ? "短任务建议直接使用原文，避免额外调用开销。" : "未发现可折叠的日志，可预览后按需精简。"
  }
}
struct Savings {
  let before: Int, after: Int, overhead: Int
  var delta: Int { before - after }
  var net: Int { delta - overhead }
  var uses: Int? { delta > 0 ? max(1, overhead / delta + 1) : nil }
  var note: String {
    if delta <= 0 { return "未减少输入，建议保留原文。" }
    if overhead == 0 { return "本地处理无需 API，预计每次少输入 " + number(delta) + " tokens。" }
    return "对比原文，单次复用估算" + (net > 0 ? "净省 " : "净增 ") + number(abs(net)) + " tokens · 复用至少 "
      + String(uses ?? 1) + " 次可抵消本次编辑开销。"
  }
}
