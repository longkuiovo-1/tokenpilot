import Foundation

// Parse read-only commands, never interpret user shell syntax or execute a command in a hook.
struct ReadRequest {
  let url: URL
  let key: String, stamp: String, size: Int, whole: Bool
  init?(_ name: String, _ args: Map, cwd: String) {
    guard name == "Bash", let command = args["command"] as? String,
      cwd.hasPrefix("/"), !command.utf8.contains(10), !command.utf8.contains(13)
    else { return nil }
    let pattern =
      #"^(?:/(?:usr/)?bin/)?(cat|(?:head|tail)(?:[ \t]+(?:-n[ \t]*|-)[1-9][0-9]*)?|sed[ \t]+-n[ \t]+(?:'[1-9][0-9]*(?:,[1-9][0-9]*)?p'|[1-9][0-9]*(?:,[1-9][0-9]*)?p))[ \t]+(?:--[ \t]+)?([./a-zA-Z0-9_][./a-zA-Z0-9_-]*|'[^'\x00-\x1F]+')$"#
    guard let regex = try? NSRegularExpression(pattern: pattern),
      let match = regex.firstMatch(in: command, range: NSRange(command.startIndex..., in: command)),
      let opRange = Range(match.range(at: 1), in: command),
      let pathRange = Range(match.range(at: 2), in: command)
    else { return nil }
    let op = String(command[opRange])
    let arg = command[pathRange]
    let path = arg.first == "'" ? String(arg.dropFirst().dropLast()) : String(arg)
    guard !path.hasPrefix("-") else { return nil }
    let dir = URL(fileURLWithPath: cwd, isDirectory: true).standardizedFileURL
      .resolvingSymlinksInPath()
    let url = URL(fileURLWithPath: path, relativeTo: dir).standardizedFileURL
      .resolvingSymlinksInPath()
    guard url.path.hasPrefix(dir.path + "/"),
      let attr = try? FileManager.default.attributesOfItem(atPath: url.path),
      attr[.type] as? FileAttributeType == .typeRegular,
      let bytes = attr[.size] as? Int, bytes >= 512,
      let modified = attr[.modificationDate] as? Date,
      let inode = attr[.systemFileNumber] as? NSNumber
    else { return nil }
    self.url = url
    size = bytes
    whole = op == "cat"
    key = fingerprint(op + "|" + url.path)
    stamp = "\(inode)-\(modified.timeIntervalSince1970.bitPattern)-\(bytes)"
  }
  func complete(_ response: String) -> Bool {
    guard !response.contains("tokens truncated"), !response.contains("output truncated"),
      !response.contains("�"), !response.contains("\0")
    else { return false }
    return whole ? response.utf8.count == size : !response.isEmpty && response.utf8.count <= size
  }
}

struct LogReduction {
  let output: String
  let counts: ReductionCounts
  init?(_ raw: String) {
    guard (1024...32768).contains(raw.utf8.count), !raw.utf8.contains(13),
      !raw.contains("\u{1b}"), !raw.contains("[TokenPilot")
    else { return nil }
    let lines = raw.components(separatedBy: "\n")
    var kept = [String]()
    var removed = 0
    var i = 0
    while i < lines.count {
      let line = lines[i]
      var next = i + 1
      while next < lines.count && line.utf8.elementsEqual(lines[next].utf8) { next += 1 }
      let n = next - i
      if n >= 4,
        line.range(of: #"(?i)^\s*\[?(info|debug|trace)(?:\]|\s|:)"#, options: .regularExpression)
          != nil,
        line.range(
          of: #"(?i)\b(warn(?:ing)?|error|fail(?:ed|ure)?|fatal|exception|panic)\b"#,
          options: .regularExpression) == nil
      {
        kept.append(line)
        kept.append("[TokenPilot: previous line repeated \(n) times total]")
        removed += n - 1
      } else {
        kept.append(contentsOf: lines[i..<next])
      }
      i = next
    }
    guard removed > 0 else { return nil }
    let result = kept.joined(separator: "\n")
    // Keep the feedback below Codex's default spill threshold. Leave marginal savings alone.
    guard result.utf8.count <= 2000, result.utf8.count * 4 <= raw.utf8.count * 3,
      raw.estimate - result.estimate >= 128
    else { return nil }
    output = result
    counts = ReductionCounts(
      calls: 1, lines: removed, before: raw.utf8.count, after: result.utf8.count,
      estimated: raw.estimate - result.estimate)
  }
}
