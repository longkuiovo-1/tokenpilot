import Foundation

struct PilotError: LocalizedError {
  var message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}

struct Integration {
  let home: URL
  let helper: URL
  static let current = Integration(
    home: FileManager.default.homeDirectoryForCurrentUser,
    helper: ActivityStore.local.root.appendingPathComponent("tokenpilot-hook"))
  var config: URL { home.appendingPathComponent(".codex/hooks.json") }
  var command: String {
    "'" + helper.path.replacingOccurrences(of: "'", with: "'\\''") + "' codex"
  }
  var installed: Bool {
    guard FileManager.default.isExecutableFile(atPath: helper.path),
      let data = try? Data(contentsOf: config),
      let settings = try? JSONSerialization.jsonObject(with: data) as? Map,
      let hooks = settings["hooks"] as? Map
    else { return false }
    return hookEvents.allSatisfy { event in
      (hooks[event] as? [Map] ?? []).contains { group in
        (group["hooks"] as? [Map] ?? []).contains { $0["command"] as? String == command }
      }
    }
  }
  // Events from before a reinstall are historical, not evidence the new helper is running.
  func receivedEvents(_ data: ActivityData) -> Set<String> {
    guard
      let changed = try? helper.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate,
      let configured = try? config.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate
    else { return [] }
    return Set(hookEvents.filter { (data.events?[$0] ?? .distantPast) >= max(changed, configured) })
  }
  func set(enabled: Bool, source: URL) throws {
    let fm = FileManager.default
    if !enabled && helper == Self.current.helper
      && fm.fileExists(atPath: ActivityStore.local.file.path)
    {
      try ActivityStore.local.update { $0.approvedLog = nil }
    }
    let url = config
    let directory = url.deletingLastPathComponent()
    let error = PilotError("配置为链接或格式不兼容，已停止写入。请检查 " + url.lastPathComponent)
    if (try? fm.destinationOfSymbolicLink(atPath: url.path)) != nil
      || (try? fm.destinationOfSymbolicLink(atPath: directory.path)) != nil
    {
      throw error
    }
    let old = fm.fileExists(atPath: url.path) ? try Data(contentsOf: url) : nil
    if !enabled && old == nil { return }
    guard var doc = try JSONSerialization.jsonObject(with: old ?? Data("{}".utf8)) as? Map,
      var hooks = (doc["hooks"] ?? Map()) as? Map
    else { throw error }
    for event in hookEvents {
      guard var groups = (hooks[event] ?? [Map]()) as? [Map] else { throw error }
      for i in groups.indices {
        guard let items = groups[i]["hooks"] as? [Map] else { throw error }
        groups[i]["hooks"] = items.filter { $0["command"] as? String != command }
      }
      groups.removeAll { ($0["hooks"] as? [Map])?.isEmpty == true }
      if enabled {
        let item: Map = [
          "type": "command", "command": command,
          "timeout": event == "PreToolUse" ? 75 : (event == "PostToolUse" ? 15 : 5),
        ]
        var group: Map = ["hooks": [item]]
        if event.contains("Tool") { group["matcher"] = ".*" }
        groups.append(group)
      }
      if groups.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = groups }
    }
    if hooks.isEmpty { doc.removeValue(forKey: "hooks") } else { doc["hooks"] = hooks }
    let next = try JSONSerialization.data(
      withJSONObject: doc, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try fm.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    if enabled {
      let executable = try Data(contentsOf: source)
      try fm.createDirectory(
        at: helper.deletingLastPathComponent(), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      let stage = helper.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
      defer { try? fm.removeItem(at: stage) }
      try executable.write(to: stage, options: .withoutOverwriting)
      try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stage.path)
      guard rename(stage.path, helper.path) == 0 else { throw PilotError("无法更新本地接入程序。") }
    }
    guard old == (try? Data(contentsOf: url)) else { throw PilotError("配置已被其他程序修改，请刷新后重试。") }
    if let old {
      let backup = url.appendingPathExtension("tokenpilot-backup")
      if !fm.fileExists(atPath: backup.path) {
        try old.write(to: backup, options: .withoutOverwriting)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
      }
    }
    let stage = directory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: stage) }
    guard fm.createFile(atPath: stage.path, contents: next, attributes: [.posixPermissions: 0o600]),
      rename(stage.path, url.path) == 0
    else { throw error }
  }
}
