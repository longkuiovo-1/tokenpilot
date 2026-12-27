import AppKit
import SwiftUI
import UserNotifications

enum Page: String, CaseIterable {
  case home = "用量概览"
  case activity = "任务监控"
  case lab = "优化工作台"
  case ledger = "调用记录"
  case settings = "偏好设置"
  var icon: String {
    switch self {
    case .home: return "square.grid.2x2"
    case .activity: return "waveform.path.ecg"
    case .lab: return "wand.and.stars"
    case .ledger: return "list.bullet.rectangle"
    case .settings: return "gearshape"
    }
  }
  var subtitle: String {
    switch self {
    case .home: return "Codex 本地任务与 API 用量"
    case .activity: return "查看每轮任务的消耗、工具调用和异常信号"
    case .lab: return "本地预处理，按需调用 DeepSeek"
    case .ledger: return "仅记录 TokenPilot 发起的 DeepSeek 请求"
    case .settings: return "管理模型连接、监控和通知"
    }
  }
}
class Notifications: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Notifications()
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) { completionHandler([.banner, .sound]) }
}
@MainActor final class State: ObservableObject {
  @Published var filter = 0
  @Published var search = ""
  @Published var collapsed = false
  @Published var appearance = UserDefaults.standard.string(forKey: "appearance") ?? "深色" {
    didSet { UserDefaults.standard.set(appearance, forKey: "appearance") }
  }
  @Published var showUsed = UserDefaults.standard.bool(forKey: "showUsed") {
    didSet { UserDefaults.standard.set(showUsed, forKey: "showUsed") }
  }
  @Published var overhead = 0
  @Published var reuseBaseline = 0
  @Published var summaryLevel = 1
  @Published var context = 0
  func local() {
    let edit = Optimization(source)
    result = edit.text
    reuseBaseline = edit.original.estimate
    overhead = 0
    message(edit.saved > 0 ? "本地清理完成，已保留重复次数。" : "未发现可缩短的重复日志，已保留脱敏文本。")
  }
  func resetDraft() {
    source = ""
    result = ""
    preview = ""
    notice = ""
    overhead = 0
    reuseBaseline = 0
    context = 0
  }

  @Published var key = ""
  @Published var confirm = false
  @Published var page = Page.home
  @Published var r = Report()
  @Published var last: Date?
  @Published var refreshing = false
  @Published var records = [Receipt]()
  @Published var source = ""
  @Published var result = ""
  @Published var mode = "提示词优化"
  @Published var busy = false
  @Published var notice = ""
  @Published var failed = false
  @Published var preview = ""
  @Published var showPreview = false
  @Published var showLoad = false
  @Published var selected: URL?
  @Published var loading = false
  @Published var notify = UserDefaults.standard.bool(forKey: "notify")
  @Published var watching = UserDefaults.standard.object(forKey: "watching") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(watching, forKey: "watching")
      if watching { refresh() }
    }
  }
  @Published var model = UserDefaults.standard.string(forKey: "model") ?? DeepSeek.flash {
    didSet { UserDefaults.standard.set(model, forKey: "model") }
  }
  @Published var effort = UserDefaults.standard.string(forKey: "effort") ?? "关闭" {
    didSet { UserDefaults.standard.set(effort, forKey: "effort") }
  }
  @Published var budget = UserDefaults.standard.object(forKey: "budget") as? Int ?? 1_000_000 {
    didSet { UserDefaults.standard.set(budget, forKey: "budget") }
  }
  private let monitor = Monitor()
  private var reported = Set<String>(), started = false
  private var job: Task<Void, Never>?
  private let ledger = FileManager.default.urls(
    for: .applicationSupportDirectory, in: .userDomainMask
  ).first!.appendingPathComponent("TokenPilot/usage.json")
  init() {
    if let data = try? Data(contentsOf: ledger) {
      records = (try? JSONDecoder().decode([Receipt].self, from: data)) ?? []
    }
  }
  func start() {
    if started { return }
    started = true
    UNUserNotificationCenter.current().delegate = Notifications.shared
    Task {
      while !Task.isCancelled {
        if watching { refresh() }
        try? await Task.sleep(for: .seconds(5))
      }
    }
  }
  func message(_ s: String, _ bad: Bool = false) {
    notice = s
    failed = bad
  }
  func setNotify(_ value: Bool) {
    Task {
      do {
        notify =
          value
          ? try await UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .sound,
          ]) : false
        UserDefaults.standard.set(notify, forKey: "notify")
        if value && !notify { message("请在系统设置中允许 TokenPilot 通知。", true) }
      } catch { message(error.localizedDescription, true) }
    }
  }
  func warnings(_ t: Turn) -> [String] {
    t.issues + (budget > 0 && t.tokens.total >= budget ? ["超过单任务预算 " + brief(budget)] : [])
  }
  func refresh() {
    if refreshing { return }
    refreshing = true
    Task {
      let next = await monitor.scan()
      for t in next.turns where t.updated.timeIntervalSinceNow > -90 {
        for warning in warnings(t) {
          if reported.insert(t.id + warning).inserted && notify {
            let content = UNMutableNotificationContent()
            content.title = "TokenPilot · 任务 " + t.short
            content.body = warning + "，请在 Codex 中核对进展。"
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(
              UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
          }
        }
      }
      r = next
      last = Date()
      refreshing = false
    }
  }
  func load(_ file: URL) {
    selected = file
    if !source.isEmpty || !result.isEmpty { showLoad = true } else { confirmLoad() }
  }
  func confirmLoad() {
    guard let file = selected else { return }
    loading = true
    Task {
      defer { loading = false }
      do {
        source = try await monitor.handoff(file)
        mode = "会话交接"
        result = ""
        page = .lab
        message("已在本地提取所在会话的近期对话，最多 4 万字符。请检查后再发送。")
      } catch { message(error.localizedDescription, true) }
    }
  }
  func copy(_ text: String) {
    let pb = NSPasteboard.general
    pb.clearContents()
    if pb.setString(text, forType: .string) { message("已拷贝到剪贴板，可粘贴到 Codex。") }
  }
  func fromClipboard() {
    if source.isEmpty && result.isEmpty && !busy {
      source = NSPasteboard.general.string(forType: .string) ?? ""
      mode = "提示词优化"
      if source.isEmpty { message("剪贴板中没有文本。", true) }
    } else {
      message("已保留当前草稿。可在工作台点击粘贴以替换。")
    }
  }
  func prepare() {
    let clean = Optimization(source).text
    preview = clean.estimate <= source.masked.estimate ? clean : source.masked.trimmed
    if preview.isEmpty || source.count > 80000 {
      message("请输入 1 到 80,000 个字符。", true)
      return
    }
    showPreview = true
  }
  func request(test: Bool = false) {
    guard !busy else { return }
    let material = test ? "OK" : preview.trimmed.masked
    guard !material.isEmpty else { return }
    let mode = test ? "连接测试" : mode
    let model = self.model
    let effort = self.effort
    busy = true
    notice = ""
    preview = ""
    job = Task {
      defer {
        busy = false
        job = nil
      }
      do {
        let levels = [
          "仅列出目标、阻塞项和下一步，尽量在 150 字内。", "保留决策依据与验证结果，尽量在 500 字内。", "保留关键文件、失败过程与命令，尽量在 1200 字内。",
        ]
        let requestText =
          mode == "会话交接" ? levels[summaryLevel] + "\n<对话>\n" + material + "\n</对话>" : material
        let reply = try await DeepSeek.send(requestText, mode: mode, model: model, effort: effort)
        records.insert(reply.receipt, at: 0)
        let edit = EditedText(candidate: reply.content, approved: material, mode: mode)
        if !test {
          result = edit.value
          overhead = reply.receipt.total
          reuseBaseline = source.masked.trimmed.estimate
        }
        let info = test ? "连接成功" : (edit.fallback ? "结果未缩短、不完整或关键数据变化，已保留预览文本" : "已生成，请核对内容后拷贝")
        message(info + " · " + model + " · " + number(reply.receipt.total) + " tokens")
        try FileManager.default.createDirectory(
          at: ledger.deletingLastPathComponent(), withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(records).write(to: ledger, options: .atomic)
      } catch {
        if Task.isCancelled {
          message("请求已取消，已处理的部分可能仍会计费。")
        } else {
          message(error.localizedDescription, true)
        }
      }
    }
  }
  func cancel() { job?.cancel() }
  func save(_ key: String) {
    do {
      try Vault.save(key.trimmed)
      message("密钥已保存到 macOS 钥匙串。")
    } catch { message(error.localizedDescription, true) }
  }
  func remove() {
    do {
      try Vault.remove()
      message("本机密钥已删除。")
    } catch { message(error.localizedDescription, true) }
  }
}
