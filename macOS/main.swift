import AppKit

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
    var windows: [Window] { [primary, secondary].compactMap { $0 } }
}

enum QueryError: Error { case unavailable }
func codex(_ command: String, home: URL) -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex")
    process.arguments = [command]
    var environment = ProcessInfo.processInfo.environment
    environment["CODEX_HOME"] = home.path
    for key in ["OPENAI_API_KEY", "CODEX_API_KEY", "CODEX_ACCESS_TOKEN"] { environment.removeValue(forKey: key) }
    process.environment = environment
    if home != Usage.local { process.arguments! += ["-c", "cli_auth_credentials_store=\"file\""] }
    process.standardError = FileHandle.nullDevice
    return process
}

func query(home: URL = Usage.local) throws -> Limits {
    let process = codex("app-server", home: home), input = Pipe(), output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    defer { if process.isRunning { process.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + 25) {
        if process.isRunning { process.terminate() }
    }
    let requests = [
        #"{"id":0,"method":"initialize","params":{"clientInfo":{"name":"tokeneyes","version":"1"}}}"#,
        #"{"method":"initialized","params":{}}"# + "\n" +
        #"{"id":1,"method":"account/rateLimits/read","params":{}}"#
    ]
    var buffer = Data()
    for (id, request) in requests.enumerated() {
        try input.fileHandleForWriting.write(contentsOf: Data((request + "\n").utf8))
        while true {
            while !buffer.contains(10) {
                let bytes = output.fileHandleForReading.availableData
                guard !bytes.isEmpty else { throw QueryError.unavailable }
                buffer.append(bytes)
            }
            let line = buffer.prefix(while: { $0 != 10 })
            buffer.removeFirst(line.count + 1)
            let message = try JSONSerialization.jsonObject(with: line) as? [String:Any]
            guard message?["id"] as? Int == id else { continue }
            guard let result = message?["result"] as? [String:Any] else { throw QueryError.unavailable }
            if id == 0 { break }
            guard let limits = result["rateLimits"] as? [String:Any] else { throw QueryError.unavailable }
            return try JSONDecoder().decode(Limits.self, from: JSONSerialization.data(withJSONObject: limits))
        }
    }
    throw QueryError.unavailable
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
                if !home { Image(systemName: "eye.fill").font(.title2) }
                Menu {
                    ForEach(accounts, id: \.self) { home in
                        Button {
                            select(home)
                        } label: {
                            let name = Usage.identity(home)?.email ?? "未登录"
                            Label(name + (home == Usage.local ? " · 本机 Codex" : ""), systemImage: home == current ? "checkmark" : "person")
                        }.disabled(loading || signingIn || home == current)
                    }
                    Divider()
                    Button(signingIn ? "取消登录" : "添加账号…", action: login).disabled(loading)
                } label: {
                    Text(usage.email).font(.headline).lineLimit(1).truncationMode(.middle)
                }.menuStyle(.borderlessButton).help("切换 TokenEyes 账号")
                Spacer()
                Text("Codex " + (limits?.planType?.capitalized ?? ""))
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
                Text(loading ? "正在更新…" : updated.map { "更新于 " + timestamp($0) } ?? "未更新")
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

        refresh()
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
        return [Usage.local] + files.filter { UUID(uuidString: $0.lastPathComponent) != nil && Usage.identity($0) != nil }
    }

    func select(_ home: URL) {
        guard !loading, loginProcess == nil else { return }
        current = home
        filters = UsageFilters()
        message = nil
        limits = nil
        updated = nil
        usage = Usage(email: Usage.identity(home)?.email ?? "未登录")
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
                if finished.terminationStatus == 0, Usage.identity(home) != nil {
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
        let home = current
        loading = true
        render()
        Task {
            (limits, usage) = await Task.detached { () -> (Limits?, Usage) in
                let before = Usage.identity(home)
                let result = try? query(home: home)
                let history = Usage.read(home: home)
                guard before == Usage.identity(home) else { return (nil, Usage(incomplete: true)) }
                return (result, history) }.value
            updated = limits == nil ? nil : Date()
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
        button.title = limits?.windows.first.map { " " + percent($0.remaining) } ?? (loading ? " …" : " !")
        button.toolTip = limits?.windows.first.map { $0.label + "额度剩余" }
        let screen = button.window?.screen ?? NSScreen.main
        let available = screen.map { min($0.visibleFrame.maxY, $0.frame.maxY - $0.safeAreaInsets.top) - $0.visibleFrame.minY } ?? 760
        let dashboard = Dashboard(bodyHeight: min(610, max(200, available - 140)), usage: usage, limits: limits, updated: updated, loading: loading,
            accounts: accounts, current: current, signingIn: loginProcess != nil, message: message,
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
    let sample = Usage(days: [Date(): ["A": Tokens(total: 7), "B": Tokens(total: 11)]])
    precondition(sample.scoped(to: nil).projects(since: .distantPast).count == 2)
    precondition(sample.scoped(to: "A").projects(since: .distantPast).values.reduce(Tokens(), +).total == 7)
    precondition(sample.scoped(to: "missing").days.isEmpty)
    let filters = UsageFilters()
    filters.selected = "D"
    let paths = ["A", "B", "C", "D"]
    precondition(filters.visibleProjects(paths, compact: true) == ["A", "B", "D"])
    precondition(filters.visibleProjects(paths, compact: false) == paths)
    filters.expanded = true
    precondition(filters.visibleProjects(paths, compact: true) == paths)
    let isolated = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
    precondition(codex("login", home: isolated).environment?["CODEX_HOME"] == isolated.path)
    precondition(Usage.read(home: isolated).days.isEmpty)
    let usage = Usage.read()
    let totals = usage.projects(since: .distantPast)
    print("projects", totals.count, "days", usage.days.count, "tokens", totals.values.reduce(Tokens(), +))
    precondition(!usage.incomplete)
    let limits = try query()
    for window in limits.windows {
        precondition(window.remaining >= 0 && window.remaining <= 100)
        print(limits.planType ?? "?", window.label, percent(window.remaining), window.resetsAt.map { timestamp(Date(timeIntervalSince1970: $0)) } ?? "?")
    }
    exit(0)
}
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let monitor = Monitor()
    app.delegate = monitor
    withExtendedLifetime(monitor) { app.run() }
}

