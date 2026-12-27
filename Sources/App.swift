import AppKit
import SwiftUI

@main struct TokenPilot: App {
  @StateObject private var state = State()
  var body: some Scene {
    Window("TokenPilot", id: "main") {
      RootView(s: state).task { state.start() }
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
          if state.needsReview { state.checkHooks() }
        }
    }.windowStyle(.hiddenTitleBar).defaultSize(width: 1120, height: 790)
    MenuBarExtra {
      Tray(s: state)
    } label: {
      Image(
        systemName: state.r.turns.contains(where: { $0.active && !state.warnings($0).isEmpty })
          ? "exclamationmark.triangle.fill" : "paperplane.circle.fill"
      ).task { state.start() }
    }.menuBarExtraStyle(.window)
  }
}
struct Tray: View {
  @ObservedObject var s: State
  @Environment(\.openWindow) var openWindow
  func go(_ page: Page) {
    s.page = page
    openWindow(id: "main")
    NSApp.activate(ignoringOtherApps: true)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Label("TokenPilot", systemImage: "paperplane.fill").bold()
        Spacer()
        Text(s.watching ? "监控中" : "已暂停").foregroundStyle(.secondary)
      }
      Divider()
      let counts = s.activity.daily[ActivityData.day(Date())] ?? Counters()
      Button {
        go(.clients)
      } label: {
        Label("Codex Hook · " + s.hookLabel, systemImage: "bolt.circle")
      }.buttonStyle(.plain)
      Text("今日折叠 " + number(counts.reduced.lines) + " 行 · 拦截重复读取 " + number(counts.skipped) + " 次")
        .font(.callout)
      Text("今日 Codex 用量").foregroundStyle(.secondary)
      Text(s.r.week.last?.usage.map { number($0.total) + " tokens" } ?? "暂无本地记录").font(
        .title2.bold()
      ).monospacedDigit()
      ForEach(s.r.limits) { w in
        HStack {
          Text(w.title + (s.showUsed ? "已用" : "剩余"))
          Spacer()
          Text(String(format: "%.1f%%", s.showUsed ? w.used : 100 - w.used))
        }
        ProgressView(value: max(0, min(100, s.showUsed ? w.used : 100 - w.used)), total: 100).tint(
          brand)
      }
      if let t = s.r.turns.first(where: { $0.active }) {
        Text("进行中 · " + t.short + "   " + brief(t.tokens.total) + " tokens")
        ForEach(s.warnings(t), id: \.self) { Text($0).foregroundStyle(.orange) }
      }
      if let last = s.activity.recent.first {
        Button {
          go(.clients)
        } label: {
          Text(last.message).lineLimit(3)
        }
      }
      HStack {
        Button("自动保护") { go(.clients) }
        Button("节省报告") { go(.reports) }
      }
      Button {
        go(.lab)
        s.fromClipboard()
      } label: {
        Label("从剪贴板新建优化任务", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity)
      }
      HStack {
        Button("查看概览") { go(.home) }
        Button("优化工作台") { go(.lab) }.buttonStyle(.borderedProminent).tint(brand)
        Spacer()
        Button("退出") { NSApp.terminate(nil) }
      }
    }.padding(18).frame(width: 310)
  }
}
