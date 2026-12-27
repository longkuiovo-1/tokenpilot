import SwiftUI

private struct AssistancePanel: View {
  @ObservedObject var s: State
  var body: some View {
    let file = s.activity.approvedLog
    let stats = s.activity.daily[ActivityData.day(Date())]?.assisted ?? Assisted()
    let active = file != nil && s.activity.foldLogs != false && !s.outdated && s.linked
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label("DeepSeek Flash · 日志筛选", systemImage: "sparkles").font(.headline)
        Text(active ? "已授权" : file == nil ? "未开启" : "暂停").foregroundStyle(active ? mint : muted)
        Spacer()
        if file != nil {
          Button("关闭") { s.control { $0.approvedLog = nil } }
        }
        Button(file == nil ? "选择日志并开启" : "更换日志") { s.chooseLog() }
          .disabled(!s.linked || s.outdated || s.authorizing || s.activity.foldLogs == false)
      }
      if let file {
        Text(file.path).lineLimit(1).truncationMode(.middle).help(file.path).hint()
        if ApprovedLog(URL(fileURLWithPath: file.path)) != file {
          Text("文件已移动或替换，需重新选择。").foregroundStyle(brand)
        }
      }
      Text("仅将授权文件的普通日志行发送给 DeepSeek，按 API 用量计费。每轮限一次，每日最多六次。保留警告和错误，超时返回原文。")
        .hint().fixedSize(horizontal: false, vertical: true)
      Divider()
      HStack {
        Text("今日日志请求  \(stats.attempts)/6")
        Spacer()
        Text(
          "回执  \(stats.replies)   ·   复用  \(stats.reused)   ·   采用  \(stats.adopted)   ·   实耗  \(number(stats.tokens)) tokens"
        )
      }.monospacedDigit().font(.callout)
    }.tile(16)
  }
}

struct ClientsView: View {
  @ObservedObject var s: State
  var body: some View {
    let paused = s.activity.sessions.filter {
      $0.value.paused != nil && $0.value.touched.timeIntervalSinceNow > -86400
    }
    VStack(alignment: .leading, spacing: 15) {
      ForEach(paused.keys.sorted(), id: \.self) { id in
        if let run = paused[id] {
          HStack {
            Image(systemName: "pause.circle.fill").foregroundStyle(brand).font(.title2)
            VStack(alignment: .leading) {
              Text("Codex" + " · " + String(id.prefix(6))).bold()
              Text(run.paused ?? "").hint()
            }
            Spacer()
            Button("恢复工具执行") { s.control { $0.resume(id) } }.buttonStyle(.borderedProminent)
          }.tile(14)
        }
      }
      let live = s.hookReady
      VStack(alignment: .leading, spacing: 14) {
        HStack(spacing: 14) {
          Image(systemName: "terminal.fill").font(.title).foregroundStyle(live ? mint : blue).frame(
            width: 46, height: 46
          )
          .background((live ? mint : blue).opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
          VStack(alignment: .leading, spacing: 5) {
            Text("Codex 自动优化").font(.title2.bold())
            HStack(spacing: 7) {
              Circle().fill(live ? mint : (s.linked ? brand : muted)).frame(width: 7, height: 7)
              Text(s.hookLabel).fontWeight(.medium)
              if let last = s.activity.events?.values.max(), !s.triggered.isEmpty {
                Text("最近触发 " + last.formatted(date: .numeric, time: .shortened)).hint()
              }
            }
          }
          Spacer()
          if s.needsReview && !s.outdated {
            Button("打开审阅终端") {
              if !NSWorkspace.shared.open(HookStatus.launcher) {
                s.message("无法打开终端，请在 Codex 输入 /hooks。", true)
              }
            }.buttonStyle(.borderedProminent)
          }
          if s.linked { Button("移除 Hook") { s.link(enabled: false) } }
          if !s.linked || s.outdated {
            Button(s.outdated ? "更新 Hook" : "安装 Hook") { s.link(enabled: true) }
              .buttonStyle(.borderedProminent).controlSize(.large).tint(brand)
          }
        }
        Divider()
        HStack(spacing: 14) {
          ForEach(Array(zip(hookEvents, ["提交前预估", "读取前去重", "输出压缩"])), id: \.0) { event, caption in
            let state = s.hookStates[event] ?? .unknown
            let done = state == .ready && s.triggered.contains(event)
            Label(
              caption + (s.linked ? " · " + (done ? "已触发" : state.rawValue) : ""),
              systemImage: done ? "checkmark.circle.fill" : "circle.dashed"
            )
            .foregroundStyle(state == .ready ? mint : state == .unknown ? muted : brand)
            .font(.callout).help(event)
          }
          Spacer()
          if !s.linked { Text("~/.codex/hooks.json").hint() }
        }
        Text(s.hookHelp).hint().fixedSize(horizontal: false, vertical: true)
      }.tile()
      let today = s.activity.daily[ActivityData.day(Date())] ?? Counters()
      HStack(spacing: 12) {
        Metric(
          title: "今日自动折叠", value: number(today.reduced.lines) + " 行",
          footer: "处理 " + number(today.reduced.calls) + " 份输出",
          icon: "text.line.first.and.arrowtriangle.forward", color: blue)
        Metric(
          title: "本地折叠缩短", value: number(today.reduced.savedBytes) + " B",
          footer: "仅本地处理 · 不调用 DeepSeek",
          icon: "arrow.down.right", color: mint)
        Metric(
          title: "阻止重复读取", value: number(today.skipped) + " 次",
          footer: "暂停循环 " + number(today.pauses) + " 次", icon: "doc.on.doc")
      }
      AssistancePanel(s: s)
      HStack {
        Text("自动规则").font(.headline)
        Spacer()
        Button("查看节省报告") { s.page = .reports }.buttonStyle(.link)
      }
      VStack(spacing: 0) {
        Row(title: "提交前拦截超长正文 · 按预估 Token 数") {
          Picker(
            "正文上限",
            selection: Binding(
              get: { s.activity.promptLimit ?? 0 }, set: { v in s.control { $0.promptLimit = v } })
          ) {
            Text("只预估").tag(0)
            ForEach([2000, 4000, 8000, 16000, 32000], id: \.self) { v in Text(number(v)).tag(v) }
          }.frame(width: 130)
        }
        Divider()
        Row(title: "日志压缩总开关 · 优先在本地折叠重复行") {
          Toggle(
            "压缩日志",
            isOn: Binding(
              get: { s.activity.foldLogs != false },
              set: { flag in s.control { $0.foldLogs = flag } })
          ).toggleStyle(.switch)
        }
        Divider()
        Row(title: "跳过同轮未变的文件读取 · cat、head、tail、sed") {
          Toggle(
            "去重",
            isOn: Binding(
              get: { s.activity.preventReads },
              set: { flag in s.control { $0.preventReads = flag } })
          ).toggleStyle(.switch)
        }
        Divider()
        Row(title: "连续三次相同失败或重复拦截后暂停") {
          Toggle(
            "循环保护",
            isOn: Binding(
              get: { s.activity.stopLoops },
              set: { flag in
                s.control { db in
                  db.stopLoops = flag
                  if !flag { for key in Array(db.sessions.keys) { db.resume(key) } }
                }
              })
          ).toggleStyle(.switch)
        }
      }.tile(0)
      Text("如需原始输出，在任务开头加 [TP:RAW] 即可跳过本轮去重与压缩。循环暂停后可在此恢复，下一次工具调用最多等待 60 秒。").hint().fixedSize(
        horizontal: false, vertical: true)
      HStack {
        Text("最近事件").font(.headline)
        Spacer()
        Text("本机 · 不保存正文").hint()
      }
      VStack(alignment: .leading, spacing: 10) {
        if s.activity.recent.isEmpty { Text("发送第一条任务后，这里将显示预估消耗与模型建议。").hint() }
        ForEach(s.activity.recent.prefix(18)) { event in
          HStack(alignment: .top) {
            Text(event.date.formatted(date: .omitted, time: .standard)).hint().monospacedDigit()
            Text(String(event.session.prefix(6))).fontWeight(.medium).frame(
              width: 98, alignment: .leading)
            Text(event.message).font(.callout).fixedSize(horizontal: false, vertical: true)
          }
        }
      }.tile()
    }
  }
}
struct SavingsView: View {
  @ObservedObject var s: State
  var body: some View {
    let report = PeriodReport(days: s.days, activity: s.activity, pairs: s.measurements)
    let totals = report.counts
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Picker("", selection: $s.days) {
          Text("今日").tag(1)
          Text("近 7 天").tag(7)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 162)
        Text(ActivityData.day(report.from) + "  —  " + ActivityData.day(report.to)).hint()
        Spacer()
        Button {
          s.saveReport()
        } label: {
          Label("导出 CSV", systemImage: "square.and.arrow.up")
        }
      }
      HStack(spacing: 12) {
        Metric(
          title: "发送前分析", value: number(totals.prompts),
          footer: "超限拦截 " + number(totals.overLimit ?? 0) + " 次",
          icon: "text.magnifyingglass", color: blue)
        Metric(
          title: "重复读取拦截", value: number(totals.skipped),
          footer: "涉及文件 " + number(totals.bytes) + " B",
          icon: "doc.on.doc", color: mint)
        Metric(
          title: "循环暂停", value: number(totals.pauses),
          footer: "手动恢复 " + number(totals.resumed) + " 次", icon: "pause.circle")
      }
      let ds = totals.assisted ?? Assisted()
      VStack(alignment: .leading, spacing: 9) {
        Label("DeepSeek 自动处理 · 日志与命令行", systemImage: "sparkles").font(.headline)
        Text(
          "回执 \(ds.replies) 次   ·   复用 \(ds.reused) 次   ·   采用 \(ds.adopted) 次   ·   API 实耗 \(number(ds.tokens)) tokens"
        )
        .monospacedDigit()
        Text(
          "文本缩短 \(number(ds.bytes)) 字节，按字符估算少 \(number(ds.estimated)) 个 Token。预览不计缩短量。无法据此推算会员额度。"
        ).hint()
          .fixedSize(horizontal: false, vertical: true)
      }.tile()
      let cut = totals.reduced
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Label("本地日志折叠 · 无需 DeepSeek", systemImage: "text.alignleft").font(.headline)
          Spacer()
          Text(number(cut.calls) + " 份输出 · 折叠 " + number(cut.lines) + " 行").hint()
        }
        if cut.calls > 0 {
          Text("工具文本缩短 " + number(cut.savedBytes) + " 字节").font(.title2.bold()).foregroundStyle(
            mint)
          ValueBar(title: "原始输出 · B", value: cut.before, high: cut.before, tint: blue)
          ValueBar(title: "返回文本 · B", value: cut.after, high: cut.before, tint: mint)
          Text(
            "按字符粗估少 " + number(cut.estimated)
              + " 个输入 Token。仅比较折叠前后文本，未扣除工具提示、缓存或后续推理，无法推算实际扣费或会员额度。"
          ).fixedSize(horizontal: false, vertical: true).hint()
        } else {
          Text("这段时间还没有折叠日志。让 Codex 读取日志文件，命中规则后会自动记入。").foregroundStyle(muted)
        }
      }.tile()
      VStack(alignment: .leading, spacing: 12) {
        Text("每日明细").font(.headline)
        ForEach(0..<s.days, id: \.self) { i in
          let date = Calendar.current.date(byAdding: .day, value: -i, to: report.to)!
          let item = PeriodReport(days: 1, activity: s.activity, pairs: s.measurements, end: date)
          Divider()
          HStack {
            Text(ActivityData.day(date)).monospacedDigit()
            Spacer()
            Text(
              "分析 \(item.counts.prompts)    拦截 \(item.counts.skipped)    暂停 \(item.counts.pauses)"
            ).foregroundStyle(muted)
            Text(
              item.counts.reduced.calls == 0
                ? "—" : "缩短 " + number(item.counts.reduced.savedBytes) + " B"
            )
            .frame(width: 175, alignment: .trailing)
          }
        }
      }.tile()
      if report.verified + report.unmatched > 0 {
        VStack(alignment: .leading, spacing: 15) {
          HStack {
            Label("DeepSeek 用量对照 · 手动核算", systemImage: "arrow.left.arrow.right").font(.headline)
            Spacer()
            Text("单位 · tokens").hint()
          }
          if report.verified > 0 {
            Text((report.net < 0 ? "净增 " : "净省 ") + number(abs(report.net))).font(
              .system(size: 30, weight: .bold, design: .rounded)
            ).foregroundStyle(report.net < 0 ? brand : mint)
            ValueBar(
              title: "原文执行", value: report.raw,
              high: max(report.raw, report.optimized + report.editing), tint: blue)
            ValueBar(
              title: "优化执行 + 编辑", value: report.optimized + report.editing,
              high: max(report.raw, report.optimized + report.editing), tint: mint)
          } else {
            Text("暂无实测").font(.title2.bold())
            Text("在优化工作台处理一条任务后，选择「核算用量」即可对比两路实际消耗。").foregroundStyle(muted)
          }
          Divider()
          Text(
            "回复一致 " + number(report.verified) + " 组  ·  未匹配 " + number(report.unmatched)
              + " 组  ·  两路核算请求共用 " + number(report.measuring) + " tokens"
          ).hint()
          Button("前往优化工作台") { s.page = .lab }
        }.tile()
        Text("净差只统计完成且回复一致的对照，含编辑开销。核算会真实执行两次并分别收费，不能证明实际账单或 Codex 会员额度减少。文件大小不折算为 Token。").hint()
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}
private struct ValueBar: View {
  var title: String, value: Int, high: Int, tint: Color
  var body: some View {
    HStack {
      Text(title).frame(width: 120, alignment: .leading)
      GeometryReader { g in
        Capsule().fill(selected).overlay(alignment: .leading) {
          Capsule().fill(tint).frame(width: g.size.width * CGFloat(value) / CGFloat(max(1, high)))
        }
      }.frame(height: 9)
      Text(number(value)).monospacedDigit().frame(width: 96, alignment: .trailing)
    }
  }
}
struct CompareSheet: View {
  @ObservedObject var s: State
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("核算实际用量").font(.title2.bold())
      Text("以下两份文本将分别发送给 DeepSeek Flash 执行，产生两次费用。每次最多输出 512 tokens。请检查敏感内容。").fixedSize(
        horizontal: false, vertical: true)
      ForEach(0...1, id: \.self) { i in
        Text(i == 0 ? "处理时原文（已脱敏）" : "当前结果（已脱敏）").bold()
        ScrollView {
          Text(i == 0 ? s.measureOriginal : s.result.masked.trimmed).textSelection(.enabled).frame(
            maxWidth: .infinity, alignment: .leading
          ).padding(10)
        }.background(canvas, in: RoundedRectangle(cornerRadius: 8))
      }
      HStack {
        Text("仅回复相同且完整时计入对照净差。").hint()
        Spacer()
        Button("取消") { s.showMeasure = false }.keyboardShortcut(.cancelAction)
        Button("确认两次调用") {
          s.showMeasure = false
          s.measure()
        }.buttonStyle(.borderedProminent)
      }
    }.padding(22).frame(width: 680, height: 550)
  }
}
