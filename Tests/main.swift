import Foundation

func expect(_ value: Bool, _ label: String) {
  if !value { fatalError("FAIL " + label) }
  print("PASS " + label)
}
let sample = "sk-" + String(repeating: "a", count: 32)
expect(!("请使用（" + sample + "）").masked.contains(sample), "mask inline key")
expect(!"Authorization: Bearer example".masked.contains("example"), "mask header")
expect(
  "ERROR connection\nERROR connection\nnext".cleaned == "ERROR connection\n〔相同日志共 2 次〕\nnext",
  "logs")
expect("a\na".cleaned == "a\na", "preserve non-log duplicates")
expect(Forecast("排查性能问题", turns: []).model == DeepSeek.pro, "task routing")
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: root) }
let file = root.appendingPathComponent("session.jsonl")
let monitor = Monitor(root: root)
func row(_ type: String, _ o: Map) -> Data {
  var data = try! JSONSerialization.data(withJSONObject: [
    "type": type, "payload": o, "timestamp": ISO8601DateFormatter().string(from: Date()),
  ])
  data.append(10)
  return data
}
let u = ["input_tokens": 101, "cached_input_tokens": 95, "output_tokens": 21]
let start = row("event_msg", ["type": "task_started", "turn_id": "A"])
let response = row("token_usage_record", ["response_id": "x", "usage": u])
let fallback = row(
  "event_msg",
  [
    "type": "token_count", "info": ["total_token_usage": u],
    "rate_limits": [
      "limit_id": "codex",
      "primary": [
        "window_minutes": 300, "used_percent": 2.0,
        "resets_at": Date().timeIntervalSince1970 + 1800,
      ],
    ],
  ])
var d = start + response + response + fallback
for _ in 0..<3 {
  d.append(row("response_item", ["type": "function_call", "name": "test", "arguments": "run"]))
  d.append(
    row("response_item", ["type": "function_call_output", "output": "error: operation failed"]))
}
d.append(
  row(
    "response_item", ["type": "message", "role": "user", "content": [["text": "hello " + sample]]]))
let finished = row("event_msg", ["type": "task_complete"])
d.append(finished.prefix(10))
try d.write(to: file)
let report = await monitor.scan()
expect(report.stats(1).total == 122 && report.stats(1).cached == 95, "usage deduplication")
expect(report.limits.first?.minutes == 300, "quota reading")
expect(report.turns.first?.issues.count == 2, "duplicate operation and failure detection")
expect(report.turns.first?.active == true, "ignore incomplete record")
let handle = try FileHandle(forWritingTo: file)
try handle.seekToEnd()
try handle.write(contentsOf: finished.dropFirst(10))
try handle.close()
let next = await monitor.scan()
expect(next.turns.first?.status == "已完成" && next.stats(1).total == 122, "incremental parsing")
let handoff = try await monitor.handoff(file)
expect(handoff.contains("hello") && !handoff.contains(sample), "handoff masking")
try (start + fallback + fallback).write(to: root.appendingPathComponent("old.jsonl"))
let legacy = await monitor.scan()
expect(legacy.stats(1).total == 244, "legacy cumulative records")
let reviewer = row("turn_context", ["turn_id": "A", "model": "codex-auto-review"])
try (start + reviewer + fallback).write(to: root.appendingPathComponent("filter.jsonl"))
let filtered = await monitor.scan()
expect(filtered.stats(1).total == 244, "exclude auto review")
let cost = Receipt(
  model: DeepSeek.flash, mode: "test", input: 1_000_000, hit: 500000, output: 1_000_000)
expect(abs(cost.low - 4.51) < 0.00001, "cache price")

let fallbackResult = EditedText(candidate: "以下是一些可能的故障原因和解决方案。", approved: "请分析报错", mode: "提示词优化")
expect(fallbackResult.fallback && fallbackResult.value == "请分析报错", "reject expanded answers")
expect(
  !EditedText(candidate: "分析报错", approved: "请分析下面的报错", mode: "提示词优化").fallback,
  "retain shorter prompts")
expect(
  EditedText(candidate: "〔已达输出上限，请核对完整性〕", approved: "预览", mode: "会话交接").fallback,
  "reject truncated output")
expect(
  EditedText(candidate: "返回状态码", approved: "返回最后的状态码 404", mode: "提示词优化").fallback, "lost number")
expect(
  EditedText(candidate: "提取 405", approved: "提取状态码 403", mode: "提示词优化").fallback, "invented number")
expect(
  EditedText(candidate: "提取 405", approved: "提取状态码\nERROR code=405", mode: "提示词优化").fallback,
  "lost error line")
expect(Optimization("ERROR timeout\nERROR timeout").saved >= 0, "do not expand short logs")
expect(Savings(before: 100, after: 50, overhead: 100).uses == 3, "break-even")
expect(Savings(before: 100, after: 50, overhead: 100).net == -50, "editing overhead")
expect(Savings(before: 50, after: 50, overhead: 100).uses == nil, "zero reduction")
expect(
  Forecast("任务", turns: [], context: 32000).range != Forecast("任务", turns: []).range,
  "context affects forecast")
