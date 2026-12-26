import Foundation

enum AISource: String, CaseIterable {
    case chatGPT = "ChatGPT", gemini = "Gemini", claude = "Claude", workBuddy = "腾讯"

    var tool: String {
        switch self {
        case .chatGPT: return "Codex"
        case .gemini: return "Antigravity"
        case .claude: return "Claude Code"
        case .workBuddy: return "WorkBuddy"
        }
    }

    var menuName: String { self == .workBuddy ? tool : rawValue }

    var symbol: String {
        switch self {
        case .chatGPT: return "bubble.left.and.text.bubble.right"
        case .gemini: return "sparkle"
        case .claude: return "sun.max"
        case .workBuddy: return "briefcase"
        }
    }

    var noHistory: String {
        switch self {
        case .chatGPT: return "暂无项目记录"
        case .gemini: return "未找到含 Gemini Token 计数的记录。请在 Antigravity 中使用 Gemini 完成一次对话，再点刷新。"
        case .claude: return "未找到 Claude Code 用量记录。请在 Claude Code 中完成一次对话，再点刷新。"
        case .workBuddy: return "未找到 WorkBuddy 用量记录。请在 WorkBuddy 中完成一次对话，再点刷新。"
        }
    }

    func read(account: URL) -> (Limits?, Usage) {
        switch self {
        case .chatGPT:
            return Core.read("codex", profile: account, cli: Core.codexCLI)
        case .gemini:
            let fm = FileManager.default
            let paths = [fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/agy").path,
                         "/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
            return Core.read("gemini", cli: paths.first(where: fm.isExecutableFile(atPath:)))
        case .claude:
            return Core.read("claude")
        case .workBuddy:
            return Core.read("workbuddy")
        }
    }
}

struct BuddyCall: Decodable {
    struct Context: Decodable { let used, size: Int }
    let dateMs: Int64
    var date: Date { Date(timeIntervalSince1970: Double(dateMs) / 1000) }
    let project, model: String
    let credit: Double?
    let reset: Date?
    let context: Context?
}

enum Core {
    static let codexCLI = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"

    private struct Snapshot: Decodable {
        struct Day: Decodable {
            let projects: [String: Tokens]
            let models: [String: [String: Tokens]]
        }
        struct LogLimits: Decodable {
            let limits: Limits

            init(from decoder: Decoder) throws {
                var pair = try decoder.unkeyedContainer()
                let date = try pair.decode(Date.self)
                var value = try pair.decode(Limits.self)
                value.recordedAt = date
                limits = value
            }
        }
        let email: String?
        let planType: String?
        let limits: Limits?
        let logLimits: LogLimits?
        let days: [String: Day]
        let buddyCalls: [BuddyCall]
        let incomplete: Bool
    }

    private static func request(_ source: String, home: URL, profile: URL?, cli: String?) -> Snapshot? {
        var params = ["source": source, "home": home.path]
        params["profile"] = profile?.path
        params["cli"] = cli
        guard let bytes = try? JSONEncoder().encode(params),
              let result = String(decoding: bytes, as: UTF8.self).withCString({ tokeneyes_read($0) }) else { return nil }
        defer { tokeneyes_free(result) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(Snapshot.self, from: Data(bytes: result, count: strlen(result)))
    }

    static func email(_ profile: URL) -> String? {
        request("identity", home: FileManager.default.homeDirectoryForCurrentUser, profile: profile, cli: nil)?.email
    }

    static func read(_ source: String, home: URL = FileManager.default.homeDirectoryForCurrentUser,
                     profile: URL? = nil, cli: String? = nil) -> (Limits?, Usage) {
        guard let snapshot = request(source, home: home, profile: profile, cli: cli) else {
            return (nil, Usage(incomplete: true))
        }
        let limits = snapshot.limits ?? snapshot.logLimits?.limits
        let plan = planLabel(snapshot.limits?.planType) ?? planLabel(snapshot.planType)
            ?? planLabel(snapshot.logLimits?.limits.planType)
        var usage = Usage(email: snapshot.email ?? "账号信息不可用", plan: plan, incomplete: snapshot.incomplete,
                          buddyCalls: snapshot.buddyCalls)
        let format = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        for (key, values) in snapshot.days {
            guard let day = try? Date(key, strategy: format) else { usage.incomplete = true; continue }
            usage.days[day] = values.projects
            usage.byModel[day] = values.models
        }
        return (limits, usage)
    }
}
