import Charts
import SwiftUI

func tone(_ light: Int, _ dark: Int) -> Color {
  Color(
    nsColor: NSColor(name: nil) { appearance in
      let n = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
      return NSColor(
        srgbRed: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 255) / 255,
        blue: CGFloat(n & 255) / 255, alpha: 1)
    })
}
let brand = tone(0xC54712, 0xFF884B)
let blue = tone(0x1262BF, 0x79B6FD)
let ink = tone(0x1B1E25, 0xEEEEF2)
let mint = tone(0x087D63, 0x55D5AF)
let muted = tone(0x626775, 0xACAEB9)
let canvas = tone(0xF8F9FA, 0x1D1D20)
let sidebar = tone(0xEFF0F2, 0x161619)
let card = tone(0xFFFFFF, 0x27272C)
let selected = tone(0xDDDFE5, 0x34343B)
let outlineColor = tone(0xDEE0E5, 0x3B3B42)
extension View {
  func tile(_ padding: CGFloat = 18) -> some View {
    self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
      .background(card, in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(outlineColor, lineWidth: 0.8))
  }
  func hint() -> some View { font(.system(size: 12)).foregroundStyle(muted) }
}
struct Side: View {
  @ObservedObject var s: State
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 9) {
        Image(systemName: "paperplane.fill").font(.system(size: 20)).foregroundStyle(brand).frame(
          width: 24)
        if !s.collapsed {
          Text("TokenPilot").font(.system(size: 18, weight: .semibold, design: .rounded))
        }
      }.padding(.horizontal, 12).frame(height: 42).padding(.bottom, 12)
      ForEach(Page.allCases, id: \.self) { p in
        if p == .clients || p == .home {
          if !s.collapsed {
            Text(p == .clients ? "CODEX HOOK" : "MAC APP").font(.system(size: 11, weight: .medium))
              .tracking(1)
              .foregroundStyle(muted).padding(.leading, 12).padding(.top, p == .home ? 18 : 0)
              .padding(.bottom, 5)
          }
        }
        if p == .settings {
          Spacer()
          Divider().padding(.vertical, 8)
        }
        Button {
          s.page = p
          s.notice = ""
        } label: {
          HStack(spacing: 10) {
            Image(systemName: p.icon).font(.system(size: 15)).frame(width: 20).foregroundStyle(
              s.page == p ? ink : muted)
            if !s.collapsed {
              Text(p.rawValue).font(.system(size: 14, weight: s.page == p ? .medium : .regular))
              Spacer()
              if p == .activity && s.r.turns.contains(where: { $0.active }) {
                Circle().fill(mint).frame(width: 7, height: 7)
              }
            }
          }.padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading).frame(
            height: 37
          )
          .background(s.page == p ? selected : Color.clear, in: RoundedRectangle(cornerRadius: 8))
          .contentShape(Rectangle())
        }.buttonStyle(.plain).help(p.rawValue)
      }
      if !s.collapsed {
        HStack(spacing: 7) {
          Circle().fill(s.watching ? mint : muted).frame(width: 7, height: 7)
          Text(s.watching ? "用量监控中" : "监控已暂停")
          Spacer()
          Text("v0.4.1")
        }.hint().padding(.horizontal, 12).padding(.top, 10)
      }
    }.padding(.horizontal, 10).padding(.top, 39).padding(.bottom, 20).frame(
      width: s.collapsed ? 70 : 196
    ).background(sidebar)
  }
}
struct Top: View {
  @ObservedObject var s: State
  var body: some View {
    HStack(spacing: 13) {
      Button {
        withAnimation(.easeInOut(duration: 0.15)) { s.collapsed.toggle() }
      } label: {
        Image(systemName: "sidebar.left").font(.system(size: 16))
      }.buttonStyle(.plain).help("展开或折叠侧栏")
      Text(s.page.rawValue).font(.system(size: 17, weight: .semibold))
      if s.page != .settings {
        HStack(spacing: 7) {
          Circle().fill(blue).frame(width: 6, height: 6)
          Text(
            s.page == .lab || s.page == .ledger
              ? (s.model == DeepSeek.flash ? "DeepSeek Flash" : "DeepSeek Pro")
              : (s.page == .clients ? "Codex Hook" : "Mac App · 本地")
          ).font(.system(size: 12))
        }.padding(.horizontal, 10).padding(.vertical, 5).background(selected, in: Capsule())
      }
      Spacer()
      if let last = s.last { Text(last.formatted(date: .omitted, time: .standard) + " 更新").hint() }
      Button {
        s.readActivity()
        s.checkHooks()
        if s.watching { s.refresh() }
      } label: {
        Image(systemName: "arrow.clockwise").font(.system(size: 14))
      }.buttonStyle(.plain).disabled(s.refreshing || s.checkingHooks).help("刷新本地数据和 Codex 信任状态")
      if s.page != .clients && s.page != .lab {
        Button {
          s.page = .lab
          s.notice = ""
        } label: {
          Label("手动优化", systemImage: "wand.and.stars").font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white).padding(.horizontal, 13).frame(height: 31).background(
              Color(red: 0.86, green: 0.30, blue: 0.07), in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).keyboardShortcut("1", modifiers: .command)
      }
    }.padding(.horizontal, 24).frame(height: 64)
  }
}
struct RootView: View {
  @ObservedObject var s: State
  var body: some View {
    HStack(spacing: 0) {
      Side(s: s)
      Rectangle().fill(outlineColor).frame(width: 1)
      VStack(alignment: .leading, spacing: 0) {
        Top(s: s)
        Divider()
        if !s.notice.isEmpty {
          HStack {
            Image(systemName: s.failed ? "exclamationmark.triangle.fill" : "info.circle")
            Text(s.notice).textSelection(.enabled)
            Spacer()
            Button {
              s.notice = ""
            } label: {
              Image(systemName: "xmark")
            }.buttonStyle(.plain)
          }.font(.callout).foregroundStyle(s.failed ? Color.red : blue).padding(11).background(
            blue.opacity(0.07))
        }
        ScrollView {
          Group {
            switch s.page {
            case .home: Overview(s: s)
            case .activity: Activity(s: s)
            case .clients: ClientsView(s: s)
            case .reports: SavingsView(s: s)
            case .lab: Lab(s: s)
            case .ledger: Ledger(s: s)
            case .settings: Preferences(s: s)
            }
          }.padding(.horizontal, 26).padding(.top, 22).padding(.bottom, 28).frame(maxWidth: 1180)
        }.id(s.page).frame(maxWidth: .infinity)
      }.background(canvas)
    }.foregroundStyle(ink).ignoresSafeArea(.container, edges: .top).frame(
      minWidth: 960, minHeight: 660
    )
    .preferredColorScheme(s.appearance == "系统" ? nil : s.appearance == "深色" ? .dark : .light)
    .environment(\.locale, Locale(identifier: "zh_CN")).tint(brand)
    .sheet(isPresented: $s.showMeasure) { CompareSheet(s: s) }
    .sheet(isPresented: $s.showPreview) { PreviewSheet(s: s) }
    .alert("替换工作台内容？", isPresented: $s.showLoad) {
      Button("取消", role: .cancel) {}
      Button("载入会话") { s.confirmLoad() }
    } message: {
      Text("将替换当前草稿和结果。载入时仅读取本地文本。")
    }
  }
}
struct Metric: View {
  var title: String, value: String, footer: String, icon: String
  var color: Color = brand
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Label(title, systemImage: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(
        color)
      Text(value).font(.system(size: 27, weight: .bold, design: .rounded)).monospacedDigit()
        .minimumScaleFactor(0.65).lineLimit(1)
      Text(footer).hint().lineLimit(1).minimumScaleFactor(0.8)
    }.tile(16)
  }
}
struct Overview: View {
  @ObservedObject var s: State
  var body: some View {
    let u = s.r.stats(1)
    let week = s.r.stats(7)
    let today = s.records.filter { Calendar.current.isDateInToday($0.date) }
    VStack(spacing: 15) {
      HStack(spacing: 12) {
        Metric(
          title: "今日 Codex", value: number(u.total),
          footer: "输入 " + brief(u.input) + "  /  输出 " + brief(u.output), icon: "bolt.fill")
        Metric(
          title: "近 7 天 Codex", value: number(week.total),
          footer: "缓存命中 " + brief(week.cached) + " 输入 tokens", icon: "calendar", color: mint)
        Metric(
          title: "今日 DeepSeek", value: number(today.reduce(0) { $0 + $1.total }),
          footer: "本应用共 \(today.count) 次调用", icon: "sparkles", color: blue)
      }
      HStack(alignment: .top, spacing: 14) {
        Weekly(s: s).tile()
        VStack(alignment: .leading, spacing: 13) {
          Text("会员额度快照").font(.headline)
          if s.r.limits.isEmpty {
            Text("尚无有效的 Codex 额度记录").hint()
          }
          ForEach(s.r.limits) { w in
            VStack(alignment: .leading, spacing: 5) {
              HStack {
                Text(w.title + (s.showUsed ? "已用" : "剩余"))
                Spacer()
                Text(String(format: "%.1f%%", s.showUsed ? w.used : 100 - w.used)).bold()
              }.font(.callout)
              GeometryReader { g in
                Capsule().fill(canvas).overlay(alignment: .leading) {
                  Capsule().fill(mint).frame(
                    width: g.size.width * max(0, min(100, s.showUsed ? w.used : 100 - w.used)) / 100
                  )
                }
              }.frame(height: 6)
              Text(w.reset.formatted(.dateTime.month().day().hour().minute()) + " 重置").hint()
            }.help("记录于 " + w.date.formatted())
          }
          Spacer(minLength: 0)
          if let stamp = s.r.limits.map(\.date).min() {
            Text("快照 · " + stamp.formatted(.dateTime.month().day().hour().minute())).hint()
          } else {
            Text("数据来自 Codex 本地记录").hint()
          }
        }.frame(minHeight: 202, alignment: .topLeading).tile().frame(width: 237)
      }
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("最近任务").font(.headline)
          Spacer()
          Button("查看全部  →") { s.page = .activity }.buttonStyle(.plain).foregroundStyle(brand)
        }
        if s.r.turns.isEmpty { EmptyReport(s: s) }
        ForEach(s.r.turns.prefix(4)) { t in
          Divider()
          TurnLine(t: t, warnings: s.warnings(t))
        }
      }.tile()
      Text("按任务开始日归集，含缓存输入，已过滤自动审核。Token 数与会员额度没有固定换算关系。").hint().frame(
        maxWidth: .infinity, alignment: .leading)
    }
  }
}
struct DayValue: Identifiable {
  let id: Int, date: Date, input: Int, output: Int
  var total: Int { input + output }
}
struct Weekly: View {
  @ObservedObject var s: State
  var body: some View {
    let values: [DayValue] = (0..<7).map { i in
      let date = Calendar.current.date(byAdding: .day, value: i - 6, to: Date())!
      let usage = s.r.turns.filter { Calendar.current.isDate($0.start, inSameDayAs: date) }.reduce(
        Usage()
      ) { $0 + $1.tokens }
      return DayValue(id: i, date: date, input: usage.input, output: usage.output)
    }
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("近 7 天用量").font(.headline)
        Spacer()
        Circle().fill(blue).frame(width: 7, height: 7)
        Text("输入与输出 · tokens").hint()
      }
      Chart(values) { v in
        AreaMark(x: .value("日期", v.id), y: .value("用量", v.total)).foregroundStyle(
          LinearGradient(
            colors: [blue.opacity(0.28), blue.opacity(0.01)], startPoint: .top, endPoint: .bottom))
        LineMark(x: .value("日期", v.id), y: .value("用量", v.total)).foregroundStyle(blue).lineStyle(
          StrokeStyle(lineWidth: 2.2))
        PointMark(x: .value("日期", v.id), y: .value("用量", v.total)).foregroundStyle(blue).symbolSize(
          26)
      }.chartXAxis {
        AxisMarks(values: Array(0..<7)) { idx in
          AxisValueLabel {
            if let i = idx.as(Int.self), values.indices.contains(i) {
              Text(i == 6 ? "今天" : values[i].date.formatted(.dateTime.month(.defaultDigits).day()))
                .font(.caption).foregroundStyle(muted)
            }
          }
        }
      }.chartYAxis {
        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
          AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7, dash: [4, 4])).foregroundStyle(
            outlineColor)
          AxisValueLabel { if let n = v.as(Int.self) { Text(brief(n)).foregroundStyle(muted) } }
        }
      }.chartXScale(range: .plotDimension(startPadding: 15, endPadding: 18))
        .help(
          values.map { $0.date.formatted(date: .numeric, time: .omitted) + "  " + number($0.total) }
            .joined(separator: "\n"))
    }.frame(height: 202)
  }
}
struct EmptyReport: View {
  @ObservedObject var s: State
  var body: some View {
    Text(
      s.refreshing
        ? "正在扫描 Codex 本地记录…"
        : s.r.errors > 0 ? "部分记录无法读取，请检查 ~/.codex/sessions 的访问权限。" : "未发现近 30 天更新的 Codex 会话。"
    ).hint().padding(.vertical, 20)
  }
}
struct TurnLine: View {
  var t: Turn, warnings: [String]
  var body: some View {
    HStack(spacing: 12) {
      Circle().fill(!warnings.isEmpty ? Color.orange : t.active ? mint : muted.opacity(0.5)).frame(
        width: 7, height: 7)
      Text(t.start.formatted(.dateTime.month(.defaultDigits).day().hour().minute()))
        .monospacedDigit().frame(width: 105, alignment: .leading)
      Text(t.model).lineLimit(1).truncationMode(.middle)
      Spacer()
      Text(warnings.isEmpty ? t.label : "需关注").foregroundStyle(
        !warnings.isEmpty ? Color.orange : t.active ? mint : muted)
      Text(number(t.tokens.total)).monospacedDigit().bold().frame(width: 103, alignment: .trailing)
    }.font(.system(size: 13)).frame(height: 22)
  }
}
struct Activity: View {
  @ObservedObject var s: State

  var body: some View {
    let list = s.r.turns.filter {
      s.search.isEmpty || ($0.model + " " + $0.short).localizedCaseInsensitiveContains(s.search)
    }.filter {
      s.filter == 0 || (s.filter == 1 ? $0.active : !s.warnings($0).isEmpty)
    }
    LazyVStack(alignment: .leading, spacing: 12) {
      HStack {
        Picker("", selection: $s.filter) {
          Text("全部").tag(0)
          Text("进行中").tag(1)
          Text("需关注").tag(2)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 240)
        TextField("搜索模型或任务编号", text: $s.search).textFieldStyle(.roundedBorder).frame(maxWidth: 200)
        Spacer()
        Text("\(s.r.files) 个会话文件  ·  \(list.count) 轮任务").hint()
      }
      if list.isEmpty { Text("当前筛选下没有任务。").hint().tile() }
      ForEach(list) { t in
        VStack(alignment: .leading, spacing: 12) {
          TurnLine(t: t, warnings: s.warnings(t))
          HStack {
            Text(
              "#\(t.short)    输入 \(brief(t.tokens.input))    缓存 \(brief(t.tokens.cached))    输出 \(brief(t.tokens.output))    工具 \(t.tools) 次"
            ).hint()
            Spacer()
            Button("载入所在会话") { s.load(t.file) }.disabled(s.loading || s.busy).help(
              "仅在本地提取对话文本，供工作台预览")
          }
          ForEach(s.warnings(t), id: \.self) { warning in
            Label(warning + "，请核对任务进度", systemImage: "exclamationmark.triangle").foregroundStyle(
              .orange
            ).font(.callout)
          }
        }.tile(15)
      }
    }
  }
}
