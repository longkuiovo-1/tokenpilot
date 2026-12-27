import Foundation

// This program only submits the synthetic cases below, never local session files.
let key =
  String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)?.trimmed ?? ""
guard key.hasPrefix("sk-") else {
  print("Supply a DeepSeek key on stdin.")
  exit(1)
}
let model = DeepSeek.flash
let instruction = "请严格执行给定的抽取任务。只返回要求的单个编号或状态码，不加标点或解释。"
func answer(_ prompt: String) async throws -> Reply {
  let body: [String: Any] = [
    "model": model,
    "messages": [
      ["role": "system", "content": instruction], ["role": "user", "content": prompt],
    ], "max_tokens": 32, "stream": false, "temperature": 0, "thinking": ["type": "disabled"],
  ]
  return try await DeepSeek.complete(body, token: key, mode: "评估", model: model)
}
let cases = [
  ("short", "提取最后一个状态码，只给出状态码。状态码依次为 200、403、502。", "502"),
  (
    "logs",
    "只返回故障日志中最后的错误码。\n"
      + String(
        repeating: "INFO worker=cart operation=sync retry pending queue=default\n", count: 100)
      + "ERROR code=418 operation=sync", "418"
  ),
  (
    "mixed",
    "只返回最后一个 ERROR 事件的工单号。\n"
      + String(repeating: "DEBUG processing shard=13 phase=fetch result=ok\n", count: 18)
      + "ERROR ticket=1120\nINFO reconnecting\n"
      + String(repeating: "WARN connection pool exhausted retrying shortly\n", count: 22)
      + "ERROR ticket=9037\nINFO end", "9037"
  ),
  (
    "handoff",
    String(repeating: "用户：请保留初始版本编号 121，发布需经测试确认。\n助手：已记录候选版本，仍在等待测试。\n", count: 10)
      + "用户：测试最终通过的版本编号为 487，旧编号作废。请只返回最终通过的版本编号。", "487"
  ),
]
func counts(_ reply: Reply) -> String {
  "\(reply.receipt.input),\(reply.receipt.output),\(reply.receipt.hit)"
}
print(
  "case,raw_in,raw_out,raw_hit,local_in,local_out,local_hit,edit_in,edit_out,edit_hit,final_in,final_out,final_hit,raw_ok,local_ok,final_ok,fallback"
)
do {
  for (name, source, expected) in cases {
    let pre = Optimization(source)
    let raw = try await answer(source)
    let local = try await answer(pre.text)
    let editor = try await DeepSeek.send(
      pre.text, mode: "提示词优化", model: model, effort: "关闭", key: key)
    let edit = EditedText(candidate: editor.content, approved: pre.text, mode: "提示词优化")
    let final = try await answer(edit.value)
    print(
      [
        name, counts(raw), counts(local), counts(editor), counts(final),
        String(raw.content.trimmed == expected), String(local.content.trimmed == expected),
        String(final.content.trimmed == expected), String(edit.fallback),
      ].joined(separator: ","))
  }
} catch {
  FileHandle.standardError.write(Data(error.localizedDescription.utf8))
  exit(1)
}
