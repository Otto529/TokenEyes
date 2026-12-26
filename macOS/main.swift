import AppKit
import SQLite3

struct Limits: Decodable {
    struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let resetsAt: Double?
        var remaining: Double { max(0, 100 - usedPercent) }
        var ringColor: Color {
            if remaining > 50 { return .green }
            return remaining < 20 ? .red : .yellow
        }
        var label: String {
            switch windowDurationMins {
            case 300: return "5 小时"
            case 10080: return "每周"
            case let minutes?: return "\(minutes) 分钟"
            default: return "额度"
            }
        }
    }
    let planType: String?
    let primary, secondary: Window?
    var recordedAt: Date?
    var snapshotNote: String? { recordedAt.map { "额度快照 · " + timestamp($0) } }
    var windows: [Window] { [primary, secondary].compactMap { $0 } }
}

func planLabel(_ raw: String?) -> String? {
    guard let plan = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
    switch plan.lowercased().filter({ !"_ -$".contains($0) }) {
    case "", "unknown": return nil
    case "prolite", "pro100", "pro10x", "pro10×": return "Pro10×"
    case "pro", "pro200", "pro20x", "pro20×": return "Pro20×"
    case "promax", "pro500", "pro50x", "pro50×": return "Pro50×"
    default: return plan.capitalized
    }
}

enum QueryError: Error { case unavailable }
func codex(_ command: String, home: URL) -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: Core.codexCLI)
    process.arguments = [command]
    var environment = ProcessInfo.processInfo.environment
    environment["CODEX_HOME"] = home.path
    for key in ["OPENAI_API_KEY", "CODEX_API_KEY", "CODEX_ACCESS_TOKEN"] { environment.removeValue(forKey: key) }
    process.environment = environment
    if home != Usage.local { process.arguments! += ["-c", "cli_auth_credentials_store=\"file\""] }
    process.standardError = FileHandle.nullDevice
    return process
}

func percent(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...2))) + "%"
}
func timestamp(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "MM月dd日 HH:mm"
    return formatter.string(from: date)
}

import SwiftUI

struct Dashboard: View {
    let source: AISource
    let enabled: [AISource]
    let choose: (AISource) -> Void
    let bodyHeight: CGFloat
    let usage: Usage
    let limits: Limits?
    let updated: Date?
    let loading: Bool
    let accounts: [URL]
    let current: URL
    let signingIn: Bool
    let message: String?
    let select: (URL) -> Void
    let login: () -> Void
    let openHome: () -> Void
    let minimize: () -> Void
    let refresh: () -> Void
    let filters: UsageFilters

    var body: some View {
        Home(dashboard: self, compact: true)
            .font(.callout).controlSize(.small)
            .frame(width: 408)
            .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    @ViewBuilder func header(home: Bool) -> some View {
        HStack {
            if !home {
                Menu {
                    ForEach(enabled, id: \.self) { item in
                        Button(item.menuName) { choose(item) }.disabled(item == source || signingIn)
                    }
                } label: {
                    Image(systemName: source.symbol)
                }.fixedSize().menuStyle(.borderlessButton).help("切换 AI 模型")
            }
            if source == .chatGPT {
                Menu {
                    ForEach(accounts, id: \.self) { home in
                        Button {
                            select(home)
                        } label: {
                            let name = Core.email(home) ?? "未登录"
                            Label(name + (home == Usage.local ? " · 本机 Codex" : ""), systemImage: home == current ? "checkmark" : "person")
                        }.disabled(loading || signingIn || home == current)
                    }
                    Divider()
                    Button(signingIn ? "取消登录" : "添加账号…", action: login).disabled(loading)
                } label: {
                    Text(usage.email).font(.headline).lineLimit(1).truncationMode(.middle)
                }.menuStyle(.borderlessButton).help("切换 TokenEyes 账号")
            } else {
                Text(source.rawValue).font(.headline)
            }
            Spacer()
            Text([source.tool, usage.plan].compactMap { $0 }.joined(separator: " "))
                .lineLimit(1).layoutPriority(1)
                .font(.callout.bold()).padding(.horizontal, 12).padding(.vertical, 6)
                .glassEffect(.regular.tint(.mint.opacity(0.14)), in: Capsule())
            if !home {
                Button(action: openHome) { Label("主页", systemImage: "macwindow") }
                    .buttonStyle(.glass).help("打开主窗口")
                Button(action: minimize) {
                    Image(systemName: "minus").font(.headline).frame(width: 24, height: 24)
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain).help("最小化到菜单栏")
                .accessibilityLabel("最小化到菜单栏").keyboardShortcut("m")
            }
        }
        if let message { Text(message).font(.caption).foregroundStyle(.orange) }
    }

    var footer: some View {
            HStack(spacing: 16) {
                let prefix = limits?.recordedAt == nil ? "更新于 " : "本机读取于 "
                Text(loading ? "正在更新…" : updated.map { prefix + timestamp($0) } ?? "未更新")
                    .foregroundStyle(.secondary).font(.caption)
                Spacer()
                Button(action: refresh) { Label("刷新", systemImage: "arrow.clockwise") }
                    .disabled(loading || signingIn).keyboardShortcut("r")
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .disabled(signingIn).help("退出 TokenEyes").accessibilityLabel("退出").keyboardShortcut("q")
            }.buttonStyle(.plain)
    }

    func ring(_ window: Limits.Window) -> some View {
        ZStack {
            Circle().stroke(window.ringColor.opacity(window.remaining == 0 ? 0.5 : 0.16), lineWidth: 6)
            Circle().trim(from: 0, to: window.remaining / 100)
                .stroke(window.ringColor,
                        style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(percent(window.remaining)).font(.system(size: 17, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6).lineLimit(1).frame(width: 54)
                Text("剩余").font(.caption).foregroundStyle(.secondary)
            }
        }.frame(width: 66, height: 66).padding(3)
    }

    @ViewBuilder func resetTime(_ window: Limits.Window, alignment: HorizontalAlignment = .center) -> some View {
        if let seconds = window.resetsAt {
            let date = Date(timeIntervalSince1970: seconds)
            VStack(alignment: alignment, spacing: 2) {
                Text(timestamp(date)).monospacedDigit()
                TimelineView(.everyMinute) { tick in
                    let minutes = max(0, Int(ceil(date.timeIntervalSince(tick.date) / 60)))
                    Text(minutes == 0 ? "已到重置时间，请刷新" : (minutes >= 1440 ? "\(minutes / 1440)天 " : "") + "\(minutes / 60 % 24)小时 \(minutes % 60)分后重置")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } else { Text("重置时间未知") }
    }

}

@MainActor final class Monitor: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var appearanceObservation: NSKeyValueObservation?
    private(set) var source = UserDefaults.standard.string(forKey: "source").flatMap(AISource.init) ?? .chatGPT
    private var enabled: [AISource] {
        let saved = UserDefaults.standard.stringArray(forKey: "sources") ?? []
        return AISource.allCases.filter { $0 == .chatGPT || $0 == source || saved.contains($0.rawValue) }
    }
    private var requestID = UUID()
    var filters = UsageFilters()
    var usage = Usage()
    var loading = false
    var limits: Limits?
    var updated: Date?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A status item may inherit the menu bar appearance instead of the app appearance.
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.popover.appearance = NSApp.effectiveAppearance }
        }
        TokenHover.Target.trackNumbers()
        let bar = NSMenu()
        let appMenu = NSMenu(title: "TokenEyes")
        bar.addItem(withTitle: "TokenEyes", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "关于 TokenEyes", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 TokenEyes", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h").keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "显示全部", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 TokenEyes", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let windows = NSMenu(title: "窗口")
        bar.addItem(withTitle: "窗口", action: nil, keyEquivalent: "").submenu = windows
        windows.addItem(withTitle: "显示主页", action: #selector(showHome), keyEquivalent: "1").target = self
        windows.addItem(withTitle: "刷新用量", action: #selector(refresh), keyEquivalent: "r").target = self
        windows.addItem(.separator())
        windows.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = bar
        NSApp.windowsMenu = windows

        Updates.shared.checkIfDue()
        Timer.scheduledTimer(timeInterval: 3600, target: Updates.shared,
                             selector: #selector(Updates.checkIfDue), userInfo: nil, repeats: true)
        select(current)
        showHome()
        Timer.scheduledTimer(timeInterval: 300, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showHome()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let loginProcess, loginProcess.isRunning { loginProcess.terminate() }
    }

    let profiles = URL.applicationSupportDirectory.appendingPathComponent("TokenEyes/Accounts")
    var current = Usage.local
    var loginProcess: Process?
    var message: String?
    var accounts: [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: profiles, includingPropertiesForKeys: nil)) ?? []
        return [Usage.local] + files.filter { UUID(uuidString: $0.lastPathComponent) != nil && Core.email($0) != nil }
    }

    func choose(_ next: AISource) {
        guard next != source, loginProcess == nil else { return }
        source = next
        UserDefaults.standard.set(enabled.map(\.rawValue), forKey: "sources")
        UserDefaults.standard.set(next.rawValue, forKey: "source")
        select(current)
    }

    func select(_ home: URL) {
        guard loginProcess == nil else { return }
        current = home
        loading = false
        filters = UsageFilters()
        message = nil
        limits = nil
        updated = nil
        usage = source == .chatGPT ? Core.read("identity", profile: home).1 : Usage()
        refresh()
    }

    func login() {
        if let process = loginProcess {
            if process.isRunning { process.terminate() }
            return
        }
        guard !loading else { return }
        let home = profiles.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let process = codex("login", home: home)
        process.standardOutput = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            Task { @MainActor in
                guard let self else { return }
                self.loginProcess = nil
                if finished.terminationStatus == 0, Core.email(home) != nil {
                    self.select(home)
                } else {
                    self.message = "登录已取消或失败，原账号未变"
                    self.render()
                }
            }
        }
        do {
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try process.run()
            loginProcess = process
            message = "请在浏览器中登录，可从账号菜单取消"
        } catch { message = "无法启动 Codex 登录" }
        render()
    }

    @objc func refresh() {
        guard !loading, loginProcess == nil else { return }
        let home = current, active = source, id = UUID()
        requestID = id
        loading = true
        render()
        Task {
            let snapshot = await Task.detached { active.read(account: home) }.value
            guard requestID == id else { return }
            (limits, usage) = snapshot
            updated = limits != nil || !usage.days.isEmpty ? Date() : nil
            loading = false
            render()
        }
    }

    let popover = NSPopover()

    @objc func toggle() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil) }
        else {
            render()
            popover.animates = false
            guard let view = popover.contentViewController?.view else { return }
            popover.contentSize = view.fittingSize
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            if let panel = view.window, let screen = button.window?.screen ?? panel.screen {
                let top = min(screen.visibleFrame.maxY, screen.frame.maxY - screen.safeAreaInsets.top) - 14
                panel.setFrameTopLeftPoint(NSPoint(x: panel.frame.minX, y: top))
            }
        }
    }

    var window: NSWindow?

    @objc func showHome() {
        popover.performClose(nil)
        guard let dashboard = (popover.contentViewController as? NSHostingController<Dashboard>)?.rootView else { return }
        if window == nil {
            let host = NSHostingController(rootView: Home(dashboard: dashboard))
            host.sizingOptions = []
            let page = NSWindow(contentViewController: host)
            page.title = "TokenEyes"
            page.isReleasedWhenClosed = false
            page.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            page.contentMinSize = NSSize(width: 820, height: 500)
            page.setContentSize(NSSize(width: 980, height: 680))
            page.center()
            window = page
        }
        NSApp.activate(ignoringOtherApps: true)
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
    }

    func render() {
        guard let button = item.button else { return }
        button.image = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "TokenEyes")
        button.target = self
        button.action = #selector(toggle)
        let note = limits?.snapshotNote
        button.title = limits?.windows.first.map { (note == nil ? " " : " ◷ ") + percent($0.remaining) } ?? (loading ? " …" : source == .chatGPT ? " !" : " " + source.menuName)
        button.toolTip = source.tool + (limits?.windows.first.map { " · " + $0.label + "额度剩余" } ?? " · 用量概览") + (note.map { " · " + $0 } ?? "")
        let screen = button.window?.screen ?? NSScreen.main
        let available = screen.map { min($0.visibleFrame.maxY, $0.frame.maxY - $0.safeAreaInsets.top) - $0.visibleFrame.minY } ?? 760
        let dashboard = Dashboard(source: source, enabled: enabled, choose: { [weak self] in self?.choose($0) },
            bodyHeight: min(610, max(200, available - 140)), usage: usage, limits: limits, updated: updated, loading: loading,
            accounts: source == .chatGPT ? accounts : [], current: current, signingIn: loginProcess != nil, message: message,
            select: { [weak self] in self?.select($0) }, login: { [weak self] in self?.login() },
            openHome: { [weak self] in self?.showHome() },
            minimize: { [weak self] in self?.popover.performClose(nil) },
            refresh: { [weak self] in self?.refresh() }, filters: filters)
        if let host = window?.contentViewController as? NSHostingController<Home> {
            host.rootView = Home(dashboard: dashboard)
        }
        popover.behavior = .transient
        if let host = popover.contentViewController as? NSHostingController<Dashboard> {
            host.rootView = dashboard
        } else {
            popover.contentViewController = NSHostingController(rootView: dashboard)
        }
    }
}

if CommandLine.arguments.contains("--check") {
    for (plan, label) in [("plus", "Plus"), ("go", "Go"), ("prolite", "Pro10×"),
                          ("pro_100", "Pro10×"), ("Pro $200", "Pro20×"), ("pro-500", "Pro50×"),
                          ("pro", "Pro20×"), ("promax", "Pro50×"), ("team", "Team")] {
        precondition(planLabel(plan) == label)
    }
    for (used, color) in [(49.9, Color.green), (50, .yellow), (80, .yellow), (80.1, .red), (100, .red)] {
        let window = Limits.Window(usedPercent: used, windowDurationMins: nil, resetsAt: nil)
        precondition(window.ringColor == color)
    }
    precondition(Tokens.display(999_999) == 999_999.formatted())
    precondition(Tokens.display(1_000_000) == 1_000_000.formatted())
    precondition(Tokens.display(1_250_000) == 1.25.formatted() + "M")
    precondition(Tokens.exact(1_250_001) == 1_250_001.formatted() + " Tokens")
    precondition(Tokens.display(1_250_001) == Tokens.display(1_250_000))
    precondition(Tokens.display(1_000_000_000) == "1B")
    let detail = Tokens(input: 1_250_001, output: 35, total: 1_250_036).dailyDetail(Date())
    precondition(detail.contains(Tokens.exact(1_250_036)) && detail.contains(1_250_001.formatted()) && detail.contains("35"))
    let today = Calendar.current.startOfDay(for: Date())
    let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
    let allTime = Date.distantPast..<Date.distantFuture
    let sample = Usage(days: [yesterday: ["A": Tokens(total: 3)], today: ["A": Tokens(total: 4), "B": Tokens(total: 11)]],
                       byModel: [yesterday: ["A": ["one": Tokens(total: 3)]],
                                 today: ["A": ["未知模型": Tokens(total: 4)], "B": ["one": Tokens(total: 11)]]])
    precondition(sample.models(in: allTime)["one"]?.total == 14)
    precondition(sample.models(in: yesterday..<today)["one"]?.total == 3)
    precondition(sample.scoped(to: "A").models(in: allTime)["未知模型"]?.total == 4)
    precondition(sample.scoped(to: nil).projects(since: .distantPast).count == 2)
    precondition(sample.scoped(to: "A").projects(since: .distantPast).values.reduce(Tokens(), +).total == 7)
    precondition(sample.scoped(to: "missing").days.isEmpty)
    let filters = UsageFilters()
    filters.selectedDay = today
    filters.hoveredDay = yesterday
    filters.period = 30
    precondition(filters.selectedDay == nil && filters.hoveredDay == nil)
    filters.selectedDay = today
    filters.selected = "D"
    precondition(filters.selectedDay == nil)
    let paths = ["A", "B", "C", "D"]
    precondition(filters.visibleProjects(paths, compact: true) == ["A", "B", "D"])
    precondition(filters.visibleProjects(paths, compact: false) == paths)
    filters.expanded = true
    precondition(filters.visibleProjects(paths, compact: true) == paths)
    let isolated = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: isolated, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: isolated) }
    let claude = isolated.appendingPathComponent(".claude/projects/test/a.jsonl")
    let gemini = isolated.appendingPathComponent(".gemini/antigravity-ide/brain/session/.system_generated/logs/transcript.jsonl")
    for file in [claude, gemini] {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    }
    let message = #"{"type":"assistant","timestamp":"2026-02-10T10:30:00.000Z","cwd":"/demo","message":{"id":"msg","model":"claude-test","usage":{"input_tokens":10,"cache_read_input_tokens":20,"cache_creation_input_tokens":3,"output_tokens":7}}}"#
    try [message, message].joined(separator: "\n").write(to: claude, atomically: true, encoding: .utf8)
    let step = #"{"type":"PLANNER_RESPONSE","model":"gemini-test","created_at":"2026-02-10T10:30:00Z","step_index":1,"input_tokens":20,"cache_read_tokens":30,"output_tokens":4}"#
    let other = step.replacingOccurrences(of: "gemini-test", with: "other").replacingOccurrences(of: "20,", with: "99,")
    try [step, step, other].joined(separator: "\n").write(to: gemini, atomically: true, encoding: .utf8)
    let claudeUsage = Core.read("claude", home: isolated).1
    let geminiUsage = Core.read("gemini", home: isolated).1
    precondition(claudeUsage.models(in: allTime)["claude-test"]?.total == 40)
    precondition(geminiUsage.models(in: allTime)["gemini-test"]?.total == 54)
    let claudeTotals = claudeUsage.projects(since: .distantPast)
    let geminiTotals = geminiUsage.projects(since: .distantPast)
    precondition(claudeTotals["/demo"]?.total == 40 && geminiTotals["会话 session"]?.total == 54)
    let buddy = isolated.appendingPathComponent(".workbuddy/projects/demo/session.jsonl")
    try FileManager.default.createDirectory(at: buddy.deletingLastPathComponent(), withIntermediateDirectories: true)
    let reply = #"{"id":"m1","type":"message","role":"assistant","timestamp":1797975624235,"sessionId":"s","cwd":"/demo","providerData":{"conversationRequestId":"req","requestModelName":"Flash","usage":{"inputTokens":30,"outputTokens":5,"totalTokens":35},"rawUsage":{"credit":0,"original_credit":0.59,"quota":{"reset_at":"1798062018"}}},"message":{"usage":{"total_tokens":35}}}"#
    let copy = reply.replacingOccurrences(of: #""sessionId":"s""#, with: #""sessionId":"copy""#)
    try copy.write(to: buddy.deletingLastPathComponent().appendingPathComponent("a-copy.jsonl"), atomically: true, encoding: .utf8)
    let second = reply.replacingOccurrences(of: "m1", with: "m2")
    try [reply, reply, second].joined(separator: "\n").write(to: buddy, atomically: true, encoding: .utf8)
    let localBuddy = Core.read("workbuddy", home: isolated).1
    precondition(localBuddy.models(in: allTime)["Flash"]?.total == 70)
    precondition(localBuddy.buddyCalls.count == 2 && localBuddy.buddyCalls.first?.credit == 0)
    precondition(localBuddy.buddyCalls.first?.reset?.timeIntervalSince1970 == 1798062018)
    precondition(localBuddy.scoped(to: "/other").buddyCalls.isEmpty && localBuddy.projects(since: .distantPast)["/demo"]?.total == 70)
    let dbPath = isolated.appendingPathComponent(".workbuddy/workbuddy.db").path
    precondition(!FileManager.default.fileExists(atPath: dbPath))
    var db: OpaquePointer?
    precondition(sqlite3_open(dbPath, &db) == SQLITE_OK)
    let fixture = #"CREATE TABLE session_usage(session_id,used,size,credit_json); INSERT INTO session_usage VALUES('s',30,300,'{"req":0.75}')"#
    precondition(sqlite3_exec(db, fixture, nil, nil, nil) == SQLITE_OK)
    sqlite3_close(db)
    let billed = Core.read("workbuddy", home: isolated).1.buddyCalls
    precondition(billed.count == 2 && billed.allSatisfy { $0.context?.size == 300 } && billed.compactMap(\.credit).reduce(0, +) == 0.75)
    precondition(codex("login", home: isolated).environment?["CODEX_HOME"] == isolated.path)
    let missing = Core.read("codex", home: isolated).1
    precondition(missing.days.isEmpty && missing.incomplete)
    let profile = isolated.appendingPathComponent(".codex")
    let sessions = profile.appendingPathComponent("sessions")
    try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
    let claims = #"{"email":"test@example.org","https://api.openai.com/auth":{"chatgpt_user_id":"user","chatgpt_plan_type":"prolite"}}"#
    let body = Data(claims.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    let auth = #"{"tokens":{"account_id":"account","id_token":"x.\#(body).x"}}"#
    try auth.write(to: profile.appendingPathComponent("auth.json"), atomically: true, encoding: .utf8)
    let noLogs = Core.read("codex", home: isolated)
    precondition(noLogs.0 == nil && noLogs.1.plan == "Pro10×")
    let log = #"""
    {"type":"session_meta","payload":{"creator_account_id":"account","creator_user_id":"user","id":"session","cwd":"demo"}}
    {"timestamp":"2026-01-01T12:00:00Z","payload":{"type":"token_count","rate_limits":{"plan_type":"plus","primary":{"used_percent":32,"window_minutes":300}}}}
    {"timestamp":"2025-12-31T12:00:00Z","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":12}}}}
    """#
    try log.write(to: sessions.appendingPathComponent("one.jsonl"), atomically: true, encoding: .utf8)
    let foreign = log.replacingOccurrences(of: #""account""#, with: #""other""#)
        .replacingOccurrences(of: "2026-01-01", with: "2026-01-02")
    try foreign.write(to: sessions.appendingPathComponent("foreign.jsonl"), atomically: true, encoding: .utf8)
    let offline = Core.read("codex", home: isolated)
    precondition(offline.1.plan == "Pro10×" && offline.0?.primary?.remaining == 68)
    precondition(offline.0?.recordedAt == Date(timeIntervalSince1970: 1767268800))
    let (currentLimits, usage) = AISource.chatGPT.read(account: Usage.local)
    let totals = usage.projects(since: .distantPast)
    precondition(usage.models(in: allTime).values.reduce(Tokens(), +).total == totals.values.reduce(Tokens(), +).total)
    print("projects", totals.count, "days", usage.days.count, "tokens", totals.values.reduce(Tokens(), +))
    precondition(!usage.incomplete)
    guard let limits = currentLimits else { throw QueryError.unavailable }
    for window in limits.windows {
        precondition(window.remaining >= 0 && window.remaining <= 100)
        print(usage.plan ?? "?", limits.snapshotNote ?? "实时额度", window.label, percent(window.remaining), window.resetsAt.map { timestamp(Date(timeIntervalSince1970: $0)) } ?? "?")
    }
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let monitor = Monitor()
        app.delegate = monitor
        withExtendedLifetime(monitor) { app.run() }
    }
}

