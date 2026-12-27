import CryptoKit
import Foundation

let hookEvents = ["UserPromptSubmit", "PreToolUse", "PostToolUse"]
func fingerprint(_ text: String) -> String {
  Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString()
}
struct ReductionCounts: Codable {
  var calls = 0, lines = 0, before = 0, after = 0, estimated = 0
  var savedBytes: Int { before - after }
  mutating func add(_ other: Self) {
    calls += other.calls
    lines += other.lines
    before += other.before
    after += other.after
    estimated += other.estimated
  }
}
struct Assisted: Codable {
  var attempts = 0, replies = 0, reused = 0, adopted = 0, tokens = 0, estimated = 0, bytes = 0
  mutating func add(_ other: Self) {
    attempts += other.attempts
    replies += other.replies
    reused += other.reused
    adopted += other.adopted
    tokens += other.tokens
    estimated += other.estimated
    bytes += other.bytes
  }
}
struct Counters: Codable {
  var assisted: Assisted?
  mutating func track(_ value: Assisted) {
    var sum = assisted ?? Assisted()
    sum.add(value)
    assisted = sum
  }
  var compression: ReductionCounts?
  var overLimit: Int?
  var reduced: ReductionCounts { compression ?? ReductionCounts() }
  mutating func addReduction(_ value: ReductionCounts) {
    var sum = reduced
    sum.add(value)
    compression = sum
  }

  var prompts = 0, skipped = 0, pauses = 0, resumed = 0, bytes = 0
}
struct Incident: Codable, Identifiable {
  var id = UUID(), date = Date()
  var session: String, message: String
}
struct Run: Codable {
  var assisted: Bool?
  var preserve: Bool?
  var owner: String
  var seen: [String: String] = [:], pending: [String: String] = [:]
  var generation = UUID(), touched = Date(), retry = "", repeats = 0, lastFailure = "", failures = 0
  var waited = false
  var paused: String?
}
struct ActivityData: Codable {
  var sessions: [String: Run] = [:], recent: [Incident] = []
  var daily: [String: Counters] = [:]
  var preventReads = true, stopLoops = true
  // Optional fields preserve the 0.3 activity journal when upgrading.
  var approvedLog: ApprovedLog? {
    didSet { if approvedLog != oldValue { logSelection = nil } }
  }
  var logSelection: SavedSelection?
  var taskSelection: SavedSelection?
  var receipts: [Receipt]?
  var foldLogs: Bool?
  var promptLimit: Int?
  var events: [String: Date]?
  mutating func received(_ name: String) {
    if events == nil { events = [:] }
    events?[name] = Date()
  }
  static func day(_ date: Date) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
  }
  mutating func record(_ key: String, _ message: String, delta: (inout Counters) -> Void) {
    let day = Self.day(Date())
    delta(&daily[day, default: Counters()])
    recent.insert(Incident(session: key, message: message), at: 0)
    recent = Array(recent.prefix(80))
    if daily.count > 62 { daily.removeValue(forKey: daily.keys.min()!) }
  }
  mutating func resume(_ key: String) {
    guard let run = sessions[key], run.paused != nil else { return }
    sessions[key] = Run(
      assisted: run.assisted, preserve: run.preserve, owner: run.owner, generation: run.generation)
    record(key, "已恢复工具执行") { $0.resumed += 1 }
  }
}
struct ActivityStore {
  static let local = ActivityStore(
    root: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
      .appendingPathComponent("TokenPilot"))
  let root: URL
  var file: URL { root.appendingPathComponent("activity.json") }
  var history: URL { root.appendingPathComponent("forecast.json") }
  func read() throws -> ActivityData {
    if !FileManager.default.fileExists(atPath: file.path) { return ActivityData() }
    return try JSONDecoder().decode(ActivityData.self, from: Data(contentsOf: file))
  }
  // The app and independent hook processes share a single short write transaction.
  func update<T>(_ action: (inout ActivityData) -> T) throws -> T {
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let fd = open(
      root.appendingPathComponent("activity.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
    defer { close(fd) }
    guard flock(fd, LOCK_EX) == 0 else { throw CocoaError(.fileLocking) }
    var state = try read()
    state.sessions = state.sessions.filter { $0.value.touched.timeIntervalSinceNow > -86400 }
    let result = action(&state)
    try JSONEncoder().encode(state).write(to: file, options: .atomic)
    return result
  }
}
