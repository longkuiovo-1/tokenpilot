import SwiftUI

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
      VStack(alignment: .leading, spacing: 15) {
        HStack(spacing: 14) {
          Image(systemName: "terminal.fill").font(.title).foregroundStyle(blue).frame(
            width: 46, height: 46
          )
          .background(blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
          VStack(alignment: .leading, spacing: 5) {
            Text("直接在 Codex 发任务").font(.title2.bold())
            Text("本机自动分析与拦截，退出 Mac App 后仍可运行。").foregroundStyle(muted)
          }
          Spacer()
          Button(s.linked ? "移除 Hook" : "启用 Hook") { s.link(enabled: !s.linked) }
            .buttonStyle(.borderedProminent).controlSize(.large).tint(s.linked ? muted : brand)
        }
        Divider()
        HStack(spacing: 8) {
          Circle().fill(s.linked ? blue : muted).frame(width: 7, height: 7)
          Text(s.linked ? "已写入配置" : "未配置").fontWeight(.medium)
          Text("~/.codex/hooks.json").hint()
          Spacer()
          Text(
            s.activity.recent.first.map {
              "上次事件 " + $0.date.formatted(date: .numeric, time: .shortened)
            } ?? "尚未收到事件"
          ).hint()
        }
      }.tile()
      Label(
        "首次启用后重启 Codex，在 /hooks 中审阅并信任 TokenPilot。发送任务后，可在下方确认是否收到事件。", systemImage: "info.circle"
      ).hint().fixedSize(horizontal: false, vertical: true)
      Text("保护规则").font(.headline)
      VStack(spacing: 0) {
        Row(title: "提交时预估消耗 · 保留原文，不调用 DeepSeek") { Text("随 Hook 启用").hint() }
        Divider()
        Row(title: "跳过本轮已成功读取且未变的文件 · 仅简单 cat 命令") {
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
      Text("暂停后，下一次工具调用最多等待 60 秒。可在此恢复，超时将拒绝执行。也可以直接在 Codex 提交新任务。").hint().fixedSize(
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
          title: "发送前分析", value: number(totals.prompts), footer: "Codex Hook",
          icon: "text.magnifyingglass", color: blue)
        Metric(
          title: "重复读取拦截", value: number(totals.skipped),
          footer: "涉及文件 "
            + ByteCountFormatter.string(fromByteCount: Int64(totals.bytes), countStyle: .file),
          icon: "doc.on.doc", color: mint)
        Metric(
          title: "循环暂停", value: number(totals.pauses),
          footer: "手动恢复 " + number(totals.resumed) + " 次", icon: "pause.circle")
      }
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
            Text(item.verified == 0 ? "—" : (item.net < 0 ? "净增 " : "净省 ") + number(abs(item.net)))
              .frame(width: 126, alignment: .trailing)
          }
        }
      }.tile()
      Text("净差只统计完成且回复一致的对照，含编辑开销。核算会真实执行两次并分别收费，不能证明实际账单或 Codex 会员额度减少。文件大小不折算为 Token。").hint()
        .fixedSize(horizontal: false, vertical: true)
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
