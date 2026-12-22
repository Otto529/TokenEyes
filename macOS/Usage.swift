import SwiftUI
import Charts

struct Tokens {
    var input = 0, output = 0, total = 0
    static func exact(_ count: Int) -> String {
        count.formatted() + " Tokens"
    }

    static func display(_ count: Int) -> String {
        guard count > 1_000_000 else { return count.formatted() }
        let billions = count >= 1_000_000_000
        let amount = Double(count) / (billions ? 1_000_000_000 : 1_000_000)
        return amount.formatted(.number.precision(.fractionLength(0...2))) + (billions ? "B" : "M")
    }

    func dailyDetail(_ day: Date) -> String {
        let date = day.formatted(.dateTime.year().month().day())
        return "\(date)\n合计 \(Self.exact(total))\n输入 \(input.formatted()) · 输出 \(output.formatted())"
    }

    static func + (a: Self, b: Self) -> Self {
        Self(input: a.input+b.input, output: a.output+b.output, total: a.total+b.total)
    }
}

struct Usage {
    typealias Object = [String: Any]
    var email = "账号信息不可用"
    var days: [Date: [String: Tokens]] = [:]
    var incomplete = false

    static let local = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    struct Identity: Equatable {
        let account, user, email: String
    }
    static func identity(_ root: URL) -> Identity? {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("auth.json")),
              let auth = try? JSONSerialization.jsonObject(with: data) as? Object,
              let tokens = auth["tokens"] as? Object, let account = tokens["account_id"] as? String,
              let jwt = tokens["id_token"] as? String, jwt.split(separator: ".").count == 3 else { return nil }
        var part = String(jwt.split(separator: ".")[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while part.count % 4 != 0 { part += "=" }
        guard let bytes = Data(base64Encoded: part),
              let claims = try? JSONSerialization.jsonObject(with: bytes) as? Object,
              let identity = claims["https://api.openai.com/auth"] as? Object,
              let user = identity["chatgpt_user_id"] as? String,
              let email = claims["email"] as? String else { return nil }
        return Identity(account: account, user: user, email: email)
    }

    static func read(home: URL = local) -> Usage {
        guard let identity = identity(home) else { return Usage(incomplete: true) }
        let account = identity.account, user = identity.user
        var result = Usage(email: identity.email)
        let root = local
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions.insert(.withFractionalSeconds)
        let seconds = ISO8601DateFormatter()
        var seen = Set<String>()
        for folder in ["sessions", "archived_sessions"] {
            guard let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in files where file.pathExtension == "jsonl" {
                guard let contents = try? String(contentsOf: file, encoding: .utf8) else { result.incomplete = true; continue }
                var previous = Tokens()
                var project: String?
                for line in contents.split(separator: "\n") {
                    guard project == nil || line.contains("\"token_count\"") else { continue }
                    guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object,
                          let p = event["payload"] as? Object else { result.incomplete = true; continue }
                    if project == nil {
                        guard event["type"] as? String == "session_meta",
                              p["creator_account_id"] as? String == account,
                              p["creator_user_id"] as? String == user,
                              let id = p["id"] as? String, seen.insert(id).inserted else { break }
                        project = p["cwd"] as? String ?? "未知目录"
                        continue
                    }
                    guard let project, p["type"] as? String == "token_count",
                          let info = p["info"] as? Object, let counts = info["total_token_usage"] as? [String:Int],
                          let input = counts["input_tokens"], let output = counts["output_tokens"], let total = counts["total_tokens"],
                          let stamp = event["timestamp"] as? String, let date = formatter.date(from: stamp) ?? seconds.date(from: stamp) else { continue }
                    if total < previous.total { previous = Tokens() }
                    let delta = Tokens(input: max(0,input-previous.input), output: max(0,output-previous.output), total: total-previous.total)
                    previous = Tokens(input: input, output: output, total: total)
                    let day = Calendar.current.startOfDay(for: date)
                    result.days[day, default: [:]][project] = (result.days[day]?[project] ?? Tokens()) + delta
                }
            }
        }
        return result
    }

    func scoped(to path: String?) -> Usage {
        guard let path else { return self }
        var result = self
        result.days = days.compactMapValues { values in values[path].map { [path: $0] } }
        return result
    }

    func projects(since start: Date) -> [String:Tokens] {
        var sums = [String:Tokens]()
        for (day, values) in days where day >= start { sums.merge(values, uniquingKeysWith: +) }
        return sums
    }
}

private extension View {
    func surface(_ inset: CGFloat = 16) -> some View {
        padding(inset)
            .background(Color(nsColor: .sectionGray), in: RoundedRectangle(cornerRadius: 16))
    }

    func selectionGlass(_ selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return background {
            if selected {
                shape.fill(.primary.opacity(0.045))
                    .glassEffect(.regular.tint(.black.opacity(0.08)).interactive(), in: shape)
                    .overlay(shape.strokeBorder(.primary.opacity(0.08)))
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension NSColor {
    static let sectionGray = NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(srgbRed: dark ? 0.105 : 0.965, green: dark ? 0.105 : 0.965, blue: dark ? 0.11 : 0.97, alpha: 1)
    }
}

final class UsageFilters: ObservableObject {
    @Published var period = 7
    @Published var expanded = false
    @Published var selected: String?

    func visibleProjects(_ paths: [String], compact: Bool) -> [String] {
        guard compact, !expanded, paths.count > 3 else { return paths }
        let first = Array(paths.prefix(3))
        guard let selected, paths.contains(selected), !first.contains(selected) else { return first }
        return Array(first.prefix(2)) + [selected]
    }
}

struct Home: View {
    let dashboard: Dashboard
    let compact: Bool
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var filters: UsageFilters

    init(dashboard: Dashboard, compact: Bool = false) {
        self.dashboard = dashboard
        self.compact = compact
        self.filters = dashboard.filters
    }

    private func overview(selected: String?) -> some View {
        Button { filters.selected = nil } label: {
            Label("用量概览", systemImage: "square.grid.2x2")
                .frame(maxWidth: compact ? nil : .infinity, alignment: .leading)
                .padding(.horizontal, 10).padding(.vertical, compact ? 5 : 10)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).selectionGlass(selected == nil)
    }

    private func projectList(_ projects: [String: Tokens], selected: String?) -> some View {
        let paths = projects.keys.sorted { projects[$0]!.total > projects[$1]!.total }
        let visible = filters.visibleProjects(paths, compact: compact)
        let peak = paths.first.flatMap { projects[$0]?.total } ?? 0
        return VStack(spacing: compact ? 2 : 5) {
            ForEach(visible, id: \.self) { path in
                let value = projects[path]!
                Button { filters.selected = path } label: {
                    VStack(spacing: compact ? 2 : 7) {
                        HStack(spacing: 6) {
                            Image(systemName: "folder").foregroundStyle(.secondary)
                            Text(URL(fileURLWithPath: path).lastPathComponent)
                                .lineLimit(1).truncationMode(.middle).help(path)
                            Spacer(minLength: 2)
                            projectNumber(value).font(.caption).layoutPriority(1)
                        }
                        ProgressView(value: Double(value.total), total: Double(max(1, peak)))
                            .tint(.secondary).controlSize(.small)
                    }.padding(.horizontal, 10).padding(.vertical, compact ? 5 : 10)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).selectionGlass(selected == path)
            }
            if paths.isEmpty { Text("暂无项目记录").foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private func navigation(_ projects: [String: Tokens], selected: String?) -> some View {
        let title = Text("项目 · 累计 Token").font(.caption.bold()).foregroundStyle(.secondary)
        if compact {
            VStack(spacing: 4) {
                HStack {
                    overview(selected: selected)
                    Spacer()
                    title
                    if projects.count > 3 {
                        Button(filters.expanded ? "收起" : "全部（\(projects.count)）") { filters.expanded.toggle() }
                    }
                }
                projectList(projects, selected: selected)
            }.surface(7)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                Label("TokenEyes", systemImage: "eye.fill")
                    .font(.title2.bold()).padding(.horizontal, 10)
                overview(selected: selected)
                title.padding(.horizontal, 10).padding(.top, 8)
                ScrollView {
                    projectList(projects, selected: selected).padding(.vertical, 3)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 24)
            .frame(width: 218).background(Color(nsColor: .sectionGray))
        }
    }

    @ViewBuilder private var quota: some View {
        if let limits = dashboard.limits, !limits.windows.isEmpty {
            HStack(spacing: compact ? 8 : 12) {
                ForEach(limits.windows.indices, id: \.self) { i in
                    let window = limits.windows[i]
                    let title = Text("账号 · " + window.label + "额度").font(.headline)
                    let used = Text("已用 " + percent(window.usedPercent))
                    Group {
                        if compact {
                            VStack(spacing: 4) {
                                title
                                HStack { dashboard.ring(window); used }
                                dashboard.resetTime(window)
                            }
                        } else {
                            HStack(spacing: 16) {
                                dashboard.ring(window)
                                VStack(alignment: .leading, spacing: 5) {
                                    title
                                    used
                                    dashboard.resetTime(window, alignment: .leading)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
                    .surface(compact ? 8 : 16)
                    .accessibilityElement(children: .combine)
                }
            }
        } else if dashboard.loading {
            ProgressView("正在查询 Codex…").frame(height: 140)
        } else {
            Text(dashboard.limits == nil ? "查询失败，请检查网络和 Codex 登录状态" : "当前账号未提供额度").frame(height: 140)
        }
    }

    var body: some View {
        let projects = dashboard.usage.projects(since: .distantPast)
        let selected = filters.selected.flatMap { projects[$0] == nil ? nil : $0 }
        HStack(spacing: 0) {
            if !compact {
                navigation(projects, selected: selected)
                Divider()
            }
            VStack(spacing: compact ? 7 : 16) {
                if compact {
                    dashboard.header(home: false)
                } else {
                    HStack {
                        Text(selected.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "用量概览")
                            .font(.title.bold()).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        dashboard.header(home: true)
                    }
                }
                ScrollView {
                    VStack(spacing: compact ? 8 : 14) {
                        quota
                        if compact { navigation(projects, selected: selected) }
                        Statistics(wide: !compact, usage: dashboard.usage.scoped(to: selected), filters: filters)
                    }.padding(.vertical, 2).padding(.horizontal, compact ? 4 : 0)
                }.frame(height: compact ? dashboard.bodyHeight : nil)
                Divider()
                dashboard.footer
            }.padding(compact ? 12 : 22)
        }
        .background(scheme == .dark ? Color.black : Color.white)
    }
}

// System help tags wait for a dwell interval. Track the number itself, including in inactive windows.
struct TokenHover: NSViewRepresentable {
    let text: String
    var day: Date?

    final class Target: NSView {
        var day: Date?
        var text = "" {
            didSet { if text != oldValue, tip != nil { show() } }
        }
        private var tip: NSPanel?
        private static weak var current: Target?
        private static let targets = NSHashTable<Target>.weakObjects()

        static func trackNumbers() {
            NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .scrollWheel, .leftMouseDown, .keyDown]) { event in
                let target = event.type == .mouseMoved ? targets.allObjects.first { view in
                    guard let window = view.window, window === event.window, !view.isHiddenOrHasHiddenAncestor else { return false }
                    return view.visibleRect.contains(view.convert(event.locationInWindow, from: nil))
                } : nil
                if current !== target {
                    current?.hide()
                    target?.show()
                }
                return event
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                window.acceptsMouseMovedEvents = true
                Self.targets.add(self)
            } else {
                Self.targets.remove(self)
            }
        }

        override var acceptsFirstResponder: Bool { day != nil }
        override func hitTest(_ point: NSPoint) -> NSView? { day == nil ? nil : super.hitTest(point) }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
            show()
        }

        override func keyDown(with event: NSEvent) {
            guard let day, let window, event.specialKey == .leftArrow || event.specialKey == .rightArrow else {
                super.keyDown(with: event)
                return
            }
            let forward = event.specialKey == .rightArrow
            let next = Self.targets.allObjects.filter { target in
                guard let date = target.day, target.window === window else { return false }
                return forward ? date > day : date < day
            }.min { abs($0.day!.timeIntervalSince(day)) < abs($1.day!.timeIntervalSince(day)) } ?? self
            window.makeFirstResponder(next)
            next.show()
        }

        override func mouseEntered(with event: NSEvent) { if tip == nil { show() } }
        override func mouseExited(with event: NSEvent) { hide() }
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            hide()
            super.viewWillMove(toWindow: newWindow)
        }

        private func show() {
            guard let window, let screen = window.screen else { return }
            if Self.current !== self { Self.current?.hide() }
            Self.current = self
            let panel = tip ?? NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: false)
            let label = NSHostingView(rootView: Text(text).font(.body.monospacedDigit())
                .foregroundStyle(.white).fixedSize().padding(.horizontal, 10).padding(.vertical, 7)
                .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 8)))
            let size = label.fittingSize
            let rect = window.convertToScreen(convert(bounds, to: nil))
            let frame = screen.visibleFrame.insetBy(dx: 5, dy: 5)
            let x = min(max(rect.midX - size.width / 2, frame.minX), frame.maxX - size.width)
            let y = rect.maxY + 6 + size.height <= frame.maxY ? rect.maxY + 6 : rect.minY - size.height - 6
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.contentView = label
            panel.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: true)
            if tip == nil { window.addChildWindow(panel, ordered: .above) }
            tip = panel
        }

        private func hide() {
            guard let tip else { return }
            tip.parent?.removeChildWindow(tip)
            tip.orderOut(nil)
            self.tip = nil
            if Self.current === self { Self.current = nil }
        }
    }

    func makeNSView(context: Context) -> Target {
        let view = Target()
        view.clipsToBounds = true
        view.addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                            owner: view, userInfo: nil))
        return view
    }

    func updateNSView(_ view: Target, context: Context) {
        view.day = day
        view.text = text
    }
}

private func tokenNumber(_ count: Int, prefix: String = "", details: String = "") -> some View {
    let exact = prefix + Tokens.exact(count) + details
    return Text(prefix + Tokens.display(count))
        .overlay(TokenHover(text: exact))
        .accessibilityLabel(exact)
}

private func projectNumber(_ value: Tokens) -> some View {
    tokenNumber(value.total, details: "\n输入 \(value.input.formatted()) · 输出 \(value.output.formatted())").monospacedDigit()
}

struct Statistics: View {
    let wide: Bool
    let usage: Usage
    @ObservedObject var filters: UsageFilters
    @Environment(\.colorScheme) private var scheme
    var inputColor: Color { scheme == .dark ? .mint : Color(red: 0, green: 0.42, blue: 0.35) }
    var violet: Color { scheme == .dark ? Color(red: 0.74, green: 0.66, blue: 1) : .indigo }
    func summary(_ title: String, _ value: Tokens) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            tokenNumber(value.total).font(.system(size: wide ? 17 : 15, weight: .bold, design: .rounded))
            tokenNumber(value.input, prefix: "输入  ").foregroundStyle(inputColor)
            tokenNumber(value.output, prefix: "输出  ").foregroundStyle(violet)
        }.font(wide ? .body : .caption).lineLimit(1).minimumScaleFactor(0.78)
            .monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
    }
    func trend(since start: Date, until end: Date) -> some View {
        let days = usage.days.filter { $0.key >= start && $0.key < end }.mapValues { $0.values.reduce(Tokens(), +) }
        let peak = days.values.map { $0.input + $0.output }.max() ?? 0
        let intervals = wide ? 4 : 2
        let raw = max(1, Double(peak) / Double(intervals))
        let unit = pow(10.0, floor(log10(raw)))
        let step = Int(ceil(raw / unit) * unit)
        let ticks = (0...intervals).map { $0 * step }
        let ink: Color = scheme == .dark ? .white : .black

        let dates = days.keys.sorted()
        return Chart(dates, id: \.self) { day in
            let value = days[day]!
            BarMark(x: .value("日期", day, unit: .day), y: .value("输入", value.input))
                .foregroundStyle(ink)
            if value.output > 0 {
                BarMark(x: .value("日期", day, unit: .day), y: .value("输出", value.output))
                    .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                    .shadow(color: ink.opacity(0.8), radius: 0.8)
            }
        }
        .chartXScale(domain: start...end)
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { _ in AxisValueLabel(format: .dateTime.month().day()) } }
        .chartYScale(domain: 0...(step * intervals))
        .chartYAxis { AxisMarks(values: ticks) { AxisGridLine() } }
        // Charts flattens axis labels, so place the interactive labels in the overlay.
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let frame = proxy.plotFrame {
                    let plot = geometry[frame]
                    // Use calendar boundaries so short bars and daylight-saving days are easy to hit.
                    ForEach(dates, id: \.self) { day in
                        if let next = Calendar.current.date(byAdding: .day, value: 1, to: day),
                           let left = proxy.position(forX: day), let right = proxy.position(forX: next) {
                            TokenHover(text: days[day]!.dailyDetail(day), day: day)
                                .frame(width: right - left, height: plot.height)
                                .position(x: plot.minX + (left + right) / 2, y: plot.midY)
                        }
                    }
                    ForEach(ticks, id: \.self) { count in
                        if let y = proxy.position(forY: count) {
                            tokenNumber(count).font(.caption2).foregroundStyle(.secondary)
                                .fixedSize().frame(width: 60, alignment: .leading)
                                .position(x: plot.maxX + 35, y: plot.minY + y)
                        }
                    }
                }
            }
        }
        .padding(.trailing, 65).padding(.top, 6)
        .frame(height: wide ? 165 : 78)
    }

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = filters.period == 0 ? usage.days.keys.min() ?? today : calendar.date(byAdding: .day, value: 1-filters.period, to: today)!
        let all = usage.projects(since: .distantPast)
        let range = usage.projects(since: start)
        let end = calendar.date(byAdding: .day, value: 1, to: today)!
        VStack(alignment: .leading, spacing: wide ? 14 : 6) {
            HStack(spacing: wide ? 12 : 6) {
                summary("今日用量", (usage.days[today] ?? [:]).values.reduce(Tokens(), +)).surface(wide ? 16 : 8)
                summary(filters.period == 0 ? "全部时段" : "近 \(filters.period) 天", range.values.reduce(Tokens(), +)).surface(wide ? 16 : 8)
                summary("本机累计", all.values.reduce(Tokens(), +)).surface(wide ? 16 : 8)
            }
            VStack(spacing: wide ? 14 : 6) {
                HStack {
                    Label("Token 用量趋势", systemImage: "chart.bar").font(.headline)
                    Spacer()
                    ForEach([7, 30, 0], id: \.self) { period in
                        Button { filters.period = period } label: {
                            Text(period == 0 ? "全部" : "近 \(period) 天")
                                .padding(.horizontal, wide ? 12 : 8).padding(.vertical, 6).contentShape(Rectangle())
                        }.buttonStyle(.plain).selectionGlass(filters.period == period)
                    }
                }
                trend(since: start, until: end)
            }.surface(wide ? 16 : 9)
            Text("仅统计本机可匹配的 Codex 会话，输入含缓存。总量采用日志记录值。").font(.caption).foregroundStyle(.secondary)
            if usage.incomplete { Text("部分记录读取失败，统计可能不完整").foregroundStyle(.orange) }
        }
    }
}
