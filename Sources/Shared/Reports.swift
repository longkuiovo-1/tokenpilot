import Foundation

struct Measurement: Codable {
  let date: Date
  let before: Int, after: Int, editing: Int
  let matched: Bool
}
struct PeriodReport {
  var from: Date, to: Date
  var counts = Counters(), verified = 0, unmatched = 0, raw = 0, optimized = 0, editing = 0,
    measuring = 0
  var net: Int { raw - optimized - editing }
  var lines: [String] = []
  init(days: Int, activity: ActivityData, pairs: [Measurement], end: Date = Date()) {
    let calendar = Calendar.current
    to = end
    from = calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: end))!
    for offset in 0..<days {
      let day = ActivityData.day(calendar.date(byAdding: .day, value: offset, to: from)!)
      if let c = activity.daily[day] {
        counts.prompts += c.prompts
        counts.skipped += c.skipped
        counts.bytes += c.bytes
        counts.pauses += c.pauses
        counts.resumed += c.resumed
        let cut = c.reduced
        counts.addReduction(cut)
        let ds = c.assisted ?? Assisted()
        counts.track(ds)
        counts.overLimit = (counts.overLimit ?? 0) + (c.overLimit ?? 0)
        lines.append(
          "\(day),Codex,\(c.prompts),\(c.skipped),\(c.bytes),\(c.pauses),\(c.resumed),\(c.overLimit ?? 0),\(cut.calls),\(cut.lines),\(cut.before),\(cut.after),\(cut.estimated),\(ds.replies),\(ds.adopted),\(ds.tokens),\(ds.estimated),\(ds.bytes),\(ds.reused)"
        )
      }
    }
    for pair in pairs where pair.date >= from && pair.date <= end {
      measuring += pair.before + pair.after
      if pair.matched {
        raw += pair.before
        optimized += pair.after
        editing += pair.editing
        verified += 1
      } else {
        unmatched += 1
      }
    }
  }
  var csv: String {
    ([
      "日期,客户端,发送前分析,拦截读取,涉及文件字节,循环暂停,手动恢复,超限拦截,日志压缩次数,重复行数,原始日志字节,折叠后字节,日志预计少输入Token,自动DS回执,自动DS采用,自动DS实耗,自动DS预计少输入Token,自动DS文本缩短字节,自动DS本地复用"
    ] + lines + [
      "", "起始日期,结束日期,回复一致,未匹配,原文实耗,优化后实耗,编辑实耗,对照净差,两路核算消耗",
      "\(ActivityData.day(from)),\(ActivityData.day(to)),\(verified),\(unmatched),\(raw),\(optimized),\(editing),\(verified==0 ? "":String(net)),\(measuring)",
    ]).joined(separator: "\n") + "\n"
  }
}
