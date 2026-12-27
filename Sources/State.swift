import AppKit
import SwiftUI
import UserNotifications

enum Page: String, CaseIterable {
  case clients = "自动保护"
  case home = "用量概览"
  case activity = "任务监控"
  case reports = "节省报告"
  case lab = "优化工作台"
  case ledger = "调用记录"
  case settings = "偏好设置"
  var icon: String {
    switch self {
    case .home: return "square.grid.2x2"
    case .activity: return "waveform.path.ecg"
    case .clients: return "point.3.connected.trianglepath.dotted"
    case .reports: return "chart.bar.xaxis"
    case .lab: return "wand.and.stars"
    case .ledger: return "list.bullet.rectangle"
    case .settings: return "gearshape"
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
  @Published var activity = ActivityData()
  @Published var linked = false
  @Published var outdated = false
  @Published var triggered = Set<String>()
  private let hookSource = Bundle.main.bundleURL.appendingPathComponent(
    "Contents/Helpers/tokenpilot-hook")
  @Published var hookStates = [String: HookStatus]()
  @Published var checkingHooks = false
  var needsReview: Bool {
    hookStates.values.contains(.review) || hookStates.values.contains(.disabled)
  }
  var hookReady: Bool { linked && !outdated && hookEvents.allSatisfy { hookStates[$0] == .ready } }
  var hookLabel: String {
    if !linked { return "未安装" }
    if outdated { return "需要更新" }
    if checkingHooks { return "正在检查 Codex" }
    if hookStates.values.contains(.disabled) { return "部分事件已停用" }
    let waiting = hookStates.values.filter { $0 == .review }.count
    if waiting > 0 { return "等待 Codex 信任 · " + String(waiting) + " 项" }
    if hookStates.values.contains(.missing) { return "Codex 未加载全部事件" }
    if !hookReady { return "已安装 · 信任状态未知" }
    return triggered.isEmpty ? "已就绪 · 等待任务" : "已就绪 · 收到 " + String(triggered.count) + "/3 项事件"
  }
  var hookHelp: String {
    if !linked { return "安装后在 Codex 审阅本地程序。默认仅本地处理。" }
    if outdated { return "请更新本机 Hook，随后在 Codex 检查信任。" }
    if checkingHooks { return "只查询本机事件，不提交任务。" }
    if needsReview {
      return
        "只审阅指向 TokenPilot/tokenpilot-hook 的项目。可在 Codex 设置 → Hooks 操作，或打开终端，在 Codex 输入 /hooks。返回时会重新检查。"
    }
    if !hookReady {
      return "请在 Codex 设置 → Hooks 或 CLI 的 /hooks 检查配置。使用默认 ~/.codex 目录，必要时重启 Codex 后刷新。"
    }
    return "直接在 Codex 发任务即可。退出本应用仍可运行。原始输入框只做预估，命令行 run 可在提交前精简任务。"
  }
  func checkHooks() {
    guard linked, !outdated, !checkingHooks else { return }
    checkingHooks = true
    Task {
      let result = await Task.detached(priority: .utility) { try? HookStatus.inspect() }.value
      hookStates = linked ? result ?? [:] : [:]
      checkingHooks = false
    }
  }
  @Published var days = 1
  @Published var measureOriginal = ""
  @Published var showMeasure = false
  @Published var measurements = [Measurement]()
  @Published var filter = 0
  private var samples = [[Int]]()
  private let pairFile = ActivityStore.local.root.appendingPathComponent("comparisons.json")
  func readActivity() {
    linked = Integration.current.installed
    if !linked { hookStates = [:] }
    outdated =
      linked
      && !FileManager.default.contentsEqual(
        atPath: hookSource.path, andPath: Integration.current.helper.path)
    do {
      activity = try ActivityStore.local.read()
      triggered = linked && !outdated ? Integration.current.receivedEvents(activity) : []
    } catch {
      triggered = []
      message("本地接入记录读取失败。", true)
    }
  }
  @Published var authorizing = false
  func chooseLog() {
    guard linked && !outdated && !authorizing else { return }
    let panel = NSOpenPanel()
    panel.title = "允许 DeepSeek 自动筛选这一份日志"
    panel.message = "仅发送所选 .log 的普通日志行，可能包含敏感内容。每轮最多一次，每天最多六次，按 API 用量计费。请只选择可外发的数据。"
    panel.prompt = "同意并开启"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let file = ApprovedLog(url) else {
      message("请选择普通 .log 文件。", true)
      return
    }
    authorizing = true
    Task {
      defer { authorizing = false }
      let ok = await Task.detached {
        let task = Process()
        task.executableURL = Integration.current.helper
        task.arguments = ["authorize"]
        do { try task.run() } catch { return false }
        task.waitUntilExit()
        return task.terminationStatus == 0
      }.value
      guard ok else {
        message("请在偏好设置保存密钥，并允许本机 Hook 读取该密钥。", true)
        return
      }
      control { $0.approvedLog = file }
    }
  }
  func control(_ change: (inout ActivityData) -> Void) {
    do {
      try ActivityStore.local.update(change)
      readActivity()
    } catch { message(error.localizedDescription, true) }
  }
  func link(enabled: Bool) {
    do {
      try Integration.current.set(enabled: enabled, source: hookSource)
      readActivity()
      checkHooks()
      message(
        enabled
          ? "配置已写入，请重启 Codex 并在「设置 → Hooks」或命令行 /hooks 审阅。" : "已移除 TokenPilot 的接入配置，请重启 Codex。")
    } catch { message(error.localizedDescription, true) }
  }
  func saveReport() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "TokenPilot-" + ActivityData.day(Date()) + "-\(days)d.csv"
    if panel.runModal() == .OK, let url = panel.url {
      do {
        let report = PeriodReport(days: days, activity: activity, pairs: measurements)
        try Data(report.csv.utf8).write(to: url, options: .atomic)
        message("已导出汇总数据。")
      } catch { message(error.localizedDescription, true) }
    }
  }
  private func record(_ receipt: Receipt) throws {
    manual.insert(receipt, at: 0)
    try FileManager.default.createDirectory(
      at: ledger.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(manual).write(to: ledger, options: .atomic)
  }
  func measure() {
    let old = measureOriginal
    let new = result.masked.trimmed
    let fee = overhead
    guard !busy, !old.isEmpty, !new.isEmpty, old != new else { return }
    busy = true
    notice = ""
    job = Task {
      defer {
        busy = false
        job = nil
      }
      do {
        let baseline = try await DeepSeek.measure(old, label: "核算 · 原文")
        try record(baseline.receipt)
        try Task.checkCancellation()
        let revised = try await DeepSeek.measure(new, label: "核算 · 优化")
        try record(revised.receipt)
        let matched =
          baseline.completed && revised.completed && !baseline.content.trimmed.isEmpty
          && baseline.content.trimmed == revised.content.trimmed
        let pair = Measurement(
          date: Date(), before: baseline.receipt.total, after: revised.receipt.total, editing: fee,
          matched: matched)
        measurements.append(pair)
        try JSONEncoder().encode(measurements).write(to: pairFile, options: .atomic)
        page = .reports
        days = 1
        message(matched ? "两路回复一致，已计入对照净差。" : "回复不同或不完整，已排除本次净差。")
      } catch { message("核算未完成，已处理的请求仍可能收费。" + error.localizedDescription, true) }
    }
  }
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
    measureOriginal = edit.original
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
    measureOriginal = ""
    reuseBaseline = 0
    context = 0
  }

  @Published var key = ""
  @Published var confirm = false
  @Published var page = Page.clients
  @Published var r = Report()
  @Published var last: Date?
  @Published var refreshing = false
  @Published private var manual = [Receipt]()
  var records: [Receipt] {
    (manual + (activity.receipts ?? [])).sorted { $0.date > $1.date }
  }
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
    if let data = try? Data(contentsOf: pairFile) {
      measurements = (try? JSONDecoder().decode([Measurement].self, from: data)) ?? []
    }
    readActivity()
    if let data = try? Data(contentsOf: ledger) {
      manual = (try? JSONDecoder().decode([Receipt].self, from: data)) ?? []
    }
  }
  func start() {
    if started { return }
    started = true
    checkHooks()
    UNUserNotificationCenter.current().delegate = Notifications.shared
    Task {
      while !Task.isCancelled {
        readActivity()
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
      let nextSamples = (0...2).map { Forecast.samples($0, turns: next.turns) }
      if nextSamples != samples {
        let root = ActivityStore.local.root
        do {
          try FileManager.default.createDirectory(
            at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
          try JSONEncoder().encode(nextSamples).write(
            to: ActivityStore.local.history, options: .atomic)
          samples = nextSamples
        } catch { message("无法保存本地预测样本。", true) }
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
        try record(reply.receipt)
        let edit = EditedText(candidate: reply.content, approved: material, mode: mode)
        if !test {
          measureOriginal = source.masked.trimmed
          result = edit.value
          overhead = reply.receipt.total
          reuseBaseline = source.masked.trimmed.estimate
        }
        let info = test ? "连接成功" : (edit.fallback ? "结果未缩短、不完整或关键数据变化，已保留预览文本" : "已生成，请核对内容后拷贝")
        message(info + " · " + model + " · " + number(reply.receipt.total) + " tokens")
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
    control { $0.approvedLog = nil }
    do {
      try Vault.remove()
      message("本机密钥已删除。")
    } catch { message(error.localizedDescription, true) }
  }
}
