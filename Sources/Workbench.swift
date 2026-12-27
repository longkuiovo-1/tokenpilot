import SwiftUI

struct Models: View {
  @ObservedObject var s: State
  var body: some View {
    HStack(spacing: 14) {
      Picker("模型", selection: $s.model) {
        Text("V4.1 Flash").tag(DeepSeek.flash)
        Text("V4 Pro").tag(DeepSeek.pro)
      }.frame(width: 175)
      Picker("思考强度", selection: $s.effort) {
        Text("关闭").tag("关闭")
        Text("低").tag("low")
        Text("高").tag("high")
        Text("最高").tag("max")
      }.frame(width: 151)
    }.disabled(s.busy)
  }
}
struct Lab: View {
  @ObservedObject var s: State
  var body: some View {
    let f = Forecast(s.source, turns: s.r.turns, context: s.context)
    let local = Optimization(s.source)
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Picker("", selection: $s.mode) {
          Text("提示词优化").tag("提示词优化")
          Text("会话交接").tag("会话交接")
        }.labelsHidden().pickerStyle(.segmented).frame(width: 208).disabled(s.busy)
        Spacer()
        Models(s: s)
      }
      if s.mode == "会话交接" {
        Picker("交接详略", selection: $s.summaryLevel) {
          Text("简短").tag(0)
          Text("标准").tag(1)
          Text("详细").tag(2)
        }.pickerStyle(.segmented).frame(width: 310)
      }
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text("原始内容").font(.headline)
          Text("约 " + number(s.source.estimate) + " tokens").hint()
          Spacer()
          Button("粘贴") {
            if let t = NSPasteboard.general.string(forType: .string) {
              s.resetDraft()
              s.source = t
            }
          }.disabled(s.busy)
          Button("清空") { s.resetDraft() }.disabled(s.busy)
        }
        ZStack(alignment: .topLeading) {
          TextEditor(text: $s.source).scrollContentBackground(.hidden).disabled(s.busy).font(
            .system(size: 14)
          ).padding(9).frame(height: 148)
          if s.source.isEmpty {
            Text("输入任务或日志，也可以从任务监控页载入一段对话。").foregroundStyle(muted).padding(14).allowsHitTesting(
              false)
          }
        }.background(canvas, in: RoundedRectangle(cornerRadius: 8))
        if !s.source.trimmed.isEmpty {
          HStack {
            VStack(alignment: .leading, spacing: 5) {
              Text("预计 Codex 整轮用量   " + f.range + " tokens").bold()
              Text(f.detail).hint()
              Text("建议  " + (f.model == DeepSeek.flash ? "Flash" : "Pro") + " · 思考 " + f.effort)
                .foregroundStyle(blue)
            }
            Spacer()
            VStack(alignment: .trailing) {
              Picker("附加上下文", selection: $s.context) {
                Text("新会话").tag(0)
                Text("约 8K").tag(8000)
                Text("约 32K").tag(32000)
                Text("约 128K").tag(128000)
              }.frame(width: 180)
              Button("采用模型建议") {
                s.model = f.model
                s.effort = f.effort
              }.disabled(s.busy)
            }
          }
          Divider()
          Text(local.advice).foregroundStyle(mint).font(.callout)
        }
        HStack {
          Button("仅本地清理") { s.local() }.disabled(s.busy || s.source.trimmed.isEmpty)
          Spacer()
          if s.busy {
            ProgressView().controlSize(.small)
            Button("取消请求") { s.cancel() }
          } else {
            Button("预览并调用 DeepSeek") { s.prepare() }.buttonStyle(.borderedProminent).disabled(
              s.source.trimmed.isEmpty)
          }
        }
      }.tile()
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("处理结果").font(.headline)
          if !s.result.isEmpty { Text("约 " + number(s.result.estimate) + " tokens").hint() }
          Spacer()
          Button("核算用量") { s.showMeasure = true }.disabled(
            s.busy || s.measureOriginal.isEmpty || s.result.trimmed.isEmpty
              || s.result.masked.trimmed == s.measureOriginal || s.result.count > 80000)
          Button("拷贝结果") { s.copy(s.result) }.disabled(s.result.isEmpty)
        }
        if s.result.isEmpty {
          Text("结果仅保留在本次应用会话中。").hint().frame(height: 58)
        } else {
          let savings = Savings(
            before: s.reuseBaseline, after: s.result.estimate, overhead: s.overhead)
          Text(savings.note).font(.callout).foregroundStyle(savings.net > 0 ? mint : brand)
          Text(
            "处理时原文（脱敏后）约 " + number(s.reuseBaseline) + " · 编辑 API 实耗 " + number(s.overhead)
              + " tokens · 不含下游回复"
          ).hint()
          TextEditor(text: $s.result).disabled(s.busy).scrollContentBackground(.hidden).padding(8)
            .frame(height: 150)
            .background(canvas, in: RoundedRectangle(cornerRadius: 8))
        }
      }.tile()
      Text("本地估算仅供参考。预览前会遮盖常见凭据，发送前请复查。").hint()
    }
  }
}
struct PreviewSheet: View {
  @ObservedObject var s: State
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("确认发送内容").font(.title2.bold())
      Text(s.mode + "  ·  " + s.model + "  ·  api.deepseek.com").foregroundStyle(brand)
      Text("下方文字会连同编辑指令发送至 DeepSeek，按 API 用量计费。请移除公司机密、个人信息和未识别的凭据。").fixedSize(
        horizontal: false, vertical: true)
      TextEditor(text: $s.preview).font(.body).border(.quaternary)
      HStack {
        Text("约 " + number(s.preview.estimate) + " 输入 tokens").hint()
        Spacer()
        Button("取消") {
          s.showPreview = false
          s.preview = ""
        }.keyboardShortcut(.cancelAction)
        Button("确认发送") {
          s.showPreview = false
          s.request()
        }.buttonStyle(.borderedProminent).disabled(
          s.preview.trimmed.isEmpty || s.preview.count > 80000)
      }
    }.padding(24).frame(width: 655, height: 530).tint(brand)
  }
}
func money(_ n: Double) -> String {
  n > 0 && n < 0.0001 ? "< ¥0.0001" : String(format: "¥%.4f", n)
}
struct Ledger: View {
  @ObservedObject var s: State
  var body: some View {
    let recent = s.records.filter { $0.date.timeIntervalSinceNow > -7 * 86400 }
    let cost = recent.reduce(0.0) { $0 + $1.low }
    LazyVStack(alignment: .leading, spacing: 13) {
      HStack {
        Metric(
          title: "近 7 天调用", value: String(recent.count), footer: "包含应用内连接测试",
          icon: "arrow.up.arrow.down")
        Metric(
          title: "近 7 天 tokens", value: number(recent.reduce(0) { $0 + $1.total }),
          footer: "含推理与缓存", icon: "sparkles", color: mint)
        Metric(
          title: "估算费用区间", value: money(cost), footer: "高峰计价 " + money(cost * 2),
          icon: "yensign.circle")
      }
      Text("按空闲与高峰价格估算，使用 API 返回的缓存数据。仅统计收到完整用量的请求，实际扣费以 DeepSeek 账单为准。").hint().fixedSize(
        horizontal: false, vertical: true)
      if s.records.isEmpty { Text("暂无调用记录。可在偏好设置中测试连接。").hint().tile() }
      ForEach(s.records) { item in
        HStack {
          VStack(alignment: .leading, spacing: 6) {
            Text(item.mode + "  ·  " + item.model).bold()
            Text(
              "\(item.date.formatted())    输入 \(number(item.input))    缓存 \(number(item.hit))    输出 \(number(item.output))"
            ).hint()
          }
          Spacer()
          Text(number(item.total) + " tokens").monospacedDigit()
        }.tile(14)
      }
    }
  }
}
struct Row<Content: View>: View {
  let title: String
  @ViewBuilder var controls: () -> Content
  var body: some View {
    HStack {
      Text(title).font(.system(size: 14, weight: .medium))
      Spacer()
      controls().labelsHidden()
    }.padding(.horizontal, 18).frame(minHeight: 53)
  }
}
struct Preferences: View {
  @ObservedObject var s: State
  var body: some View {
    VStack(alignment: .leading, spacing: 17) {
      Label("外观", systemImage: "circle.lefthalf.filled").font(.headline)
      VStack(spacing: 0) {
        Row(title: "明暗模式") {
          Picker("", selection: $s.appearance) {
            ForEach(["系统", "浅色", "深色"], id: \.self) { Text($0) }
          }.frame(width: 235).pickerStyle(.segmented)
        }
        Divider()
        Row(title: "会员额度显示") {
          Picker("", selection: $s.showUsed) {
            Text("剩余").tag(false)
            Text("已用").tag(true)
          }.pickerStyle(.segmented).frame(width: 160)
        }
      }.tile(0)
      Label("DeepSeek", systemImage: "sparkles").font(.headline)
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Text("模型与推理").font(.system(size: 14, weight: .medium))
          Spacer()
          Models(s: s)
        }.padding(.horizontal, 18).frame(height: 54)
        Divider()
        HStack {
          SecureField("输入新的 API Key 以保存或替换", text: $s.key).textFieldStyle(.roundedBorder)
          Button("保存密钥") {
            s.save(s.key)
            s.key = ""
          }.disabled(s.key.isEmpty || s.busy)
          Button("删除") { s.confirm = true }.disabled(s.busy)
          Button("测试连接") { s.request(test: true) }.disabled(s.busy || !s.key.isEmpty)
          if s.busy { ProgressView().controlSize(.small) }
        }.padding(18)
        Text("密钥仅存于 macOS 钥匙串。连接测试会向 api.deepseek.com 发送 OK 并按量计费。").hint().padding(.horizontal, 18)
          .padding(.bottom, 15)
      }.tile(0)
      Label("本地监控", systemImage: "waveform.path.ecg").font(.headline)
      VStack(spacing: 0) {
        Row(title: "每 5 秒检查本地会话") { Toggle("会话更新", isOn: $s.watching).toggleStyle(.switch) }
        Divider()
        Row(title: "异常消耗与重复操作通知") {
          Toggle("通知", isOn: Binding(get: { s.notify }, set: { s.setNotify($0) })).toggleStyle(
            .switch)
        }
        Divider()
        Row(title: "单轮提醒阈值") {
          Picker("", selection: $s.budget) {
            Text("关闭").tag(0)
            ForEach([50000, 100000, 250000, 500000, 1_000_000, 2_000_000, 5_000_000], id: \.self) {
              v in Text(number(v) + " tokens").tag(v)
            }
          }.frame(width: 184)
        }
      }.tile(0)
      Text("此处仅控制 Codex 用量扫描。Codex Hook 在「自动保护」页单独管理。").hint()
      if s.r.errors > 0 { Text("有部分记录无法读取，请检查权限。").foregroundStyle(brand) }
    }.alert("从本机钥匙串删除密钥？", isPresented: $s.confirm) {
      Button("取消", role: .cancel) {}
      Button("删除", role: .destructive) { s.remove() }
    }
  }
}
