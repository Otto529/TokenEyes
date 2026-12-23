import SwiftUI

@MainActor final class Updates: NSObject, ObservableObject {
    static let shared = Updates()
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
    static let releases = URL(string: "https://github.com/Otto529/TokenEyes/releases/latest")!

    enum Status: String {
        case idle = "检查更新", checking = "正在检查…", current = "已是最新版本"
        case available = "有新版本", failed = "检查失败"
        var color: Color {
            switch self {
            case .current: return .green
            case .available: return .red
            default: return .secondary
            }
        }
    }

    @Published var settingsOpen = false
    @Published private(set) var status: Status = .idle
    @Published var automatic = UserDefaults.standard.object(forKey: "automaticUpdates") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automatic, forKey: "automaticUpdates")
            if automatic { checkIfDue() }
        }
    }

    static func compare(_ tag: String) -> Status {
        guard !tag.utf8.contains(0) else { return .failed }
        switch tokeneyes_update_available(version, tag) {
        case 1: return .available
        case 0: return .current
        default: return .failed
        }
    }

    @objc func checkIfDue() {
        guard automatic, status != .checking else { return }
        let defaults = UserDefaults.standard
        if let date = defaults.object(forKey: "releaseCheckedAt") as? Date,
           (0..<86400).contains(-date.timeIntervalSinceNow),
           let tag = defaults.string(forKey: "latestReleaseTag"), Self.compare(tag) != .failed {
            if status == .idle { status = Self.compare(tag) }
            return
        }
        check()
    }

    func check() {
        guard status != .checking else { return }
        status = .checking
        Task {
            struct Release: Decodable { let tag_name: String }
            let url = URL(string: "https://api.github.com/repos/Otto529/TokenEyes/releases/latest")!
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
            request.setValue("TokenEyes", forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { status = .failed; return }
                let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
                status = Self.compare(tag)
                if status != .failed {
                    UserDefaults.standard.set(tag, forKey: "latestReleaseTag")
                    UserDefaults.standard.set(Date(), forKey: "releaseCheckedAt")
                }
            } catch { status = .failed }
        }
    }
}

struct SidebarFooter: View {
    @ObservedObject private var updates = Updates.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { updates.settingsOpen = true } label: {
                Label("设置", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6).contentShape(Rectangle())
            }
            .keyboardShortcut(",", modifiers: .command)
            .popover(isPresented: $updates.settingsOpen, arrowEdge: .trailing) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("软件更新").font(.headline)
                    Toggle("每天自动检查更新", isOn: $updates.automatic).toggleStyle(.switch)
                    Text("仅检查 GitHub 上的正式版本。下载和安装由你手动完成。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("检查更新") { updates.check() }.disabled(updates.status == .checking)
                        Spacer()
                        Link("前往 GitHub ↗", destination: Updates.releases)
                    }.buttonStyle(.bordered)
                }.padding(18).frame(width: 284)
            }
            Button { NSApp.orderFrontStandardAboutPanel(nil) } label: {
                Label("关于 TokenEyes", systemImage: "info.circle")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6).contentShape(Rectangle())
            }
            Button {
                if updates.status == .available { NSWorkspace.shared.open(Updates.releases) }
                else { updates.check() }
            } label: {
                HStack(spacing: 6) {
                    Text("v" + Updates.version).monospacedDigit()
                    Spacer(minLength: 2)
                    Circle().fill(updates.status.color).frame(width: 7, height: 7)
                    Text(updates.status.rawValue)
                }.font(.caption).foregroundStyle(.secondary).padding(.top, 7).contentShape(Rectangle())
            }
            .disabled(updates.status == .checking)
            .help(updates.status == .available ? "前往 GitHub 下载新版本" : "检查更新")
        }.padding(.horizontal, 10).buttonStyle(.plain)
    }
}
