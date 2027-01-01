import Foundation

/// Exactly what is sent to Discord.
public struct Card: Equatable, Sendable {
    public var name: String?
    public var details: String
    public var state: String?
    public var startedAt: Date?
    public var largeImage: String?
    public var largeText: String?
    public var smallImage: String?
    public var smallText: String?
    public var repositoryURL: String?

    var payload: [String: Any] {
        var activity: [String: Any] = ["type": 0, "details": details, "instance": false]
        if let name { activity["name"] = name }
        if let state { activity["state"] = state }
        if let startedAt { activity["timestamps"] = ["start": Int(startedAt.timeIntervalSince1970 * 1000)] }
        var assets: [String: String] = [:]
        assets["large_image"] = largeImage
        assets["large_text"] = largeText
        assets["small_image"] = smallImage
        assets["small_text"] = smallText
        if !assets.isEmpty { activity["assets"] = assets }
        if let repositoryURL { activity["buttons"] = [["label": "View Repository", "url": repositoryURL]] }
        return activity
    }
}

/// The privacy boundary: turns private T3 Code state into the few fields your settings allow.
public enum CardBuilder {
    // VSCord's icons (MIT), pinned to a commit so they cannot change underneath us.
    static let iconBase = "https://raw.githubusercontent.com/leonardssh/vscord/1807e6d0e0c63adf4019d9a4d654cd3742ab559b/assets/icons/"
    // T3 Code's own app icon, pinned the same way.
    static let appIcon = "https://raw.githubusercontent.com/pingdotgg/t3code/9ed15ebc47d9f639541004bb7aa436b7636d6439/assets/prod/black-universal-1024.png"

    /// - Parameter artKeys: images uploaded to your Discord application. Only these are referenced.
    public static func card(for snapshot: Snapshot, settings: PresenceSettings,
                            artKeys: Set<String> = [], now: Date = Date()) -> Card? {
        if let thread = snapshot.featured {
            return build(thread, others: snapshot.active.count - 1 + snapshot.runningSubagents,
                         settings: settings, artKeys: artKeys)
        }
        guard let last = snapshot.lastFinished,
              now.timeIntervalSince(last.startedAt) < Double(settings.idleMinutes) * 60 else { return nil }
        return build(last, others: 0, settings: settings, artKeys: artKeys)
    }

    private static func build(_ thread: ThreadActivity, others: Int,
                              settings: PresenceSettings, artKeys: Set<String>) -> Card {
        let language = thread.file.flatMap(Language.forPath)
        let fileName = thread.file.map { ($0 as NSString).lastPathComponent }
        let action = thread.action.text
        let agents = settings.showAgentCount && others > 0 ? "+\(others) agent\(others == 1 ? "" : "s")" : ""

        // A setting that is off leaves its value empty, so custom text cannot reveal it either.
        let values = [
            "{action}": action,
            "{project}": settings.showProject ? thread.project : "",
            "{model}": settings.showModel ? thread.model : "",
            "{agents}": agents,
            "{language}": language?.name ?? "",
            "{file}": settings.showFileName ? fileName ?? "" : "",
            "{branch}": settings.showBranch ? thread.branch ?? "" : "",
            "{thread}": settings.showThreadTitle ? thread.title : "",
        ]
        let details = fill(settings.detailsTemplate, values)
            ?? action
        let state = fill(settings.stateTemplate, values)
            ?? fill("{project} · {thread} · {file} · {branch} · {model} · {agents}", values)

        let name = settings.cardName.trimmingCharacters(in: .whitespacesAndNewlines)
        var card = Card(name: name.isEmpty ? nil : clip(name), details: clip(details), state: state.map(clip),
                        largeImage: appIcon, largeText: "T3 Code")
        if settings.showElapsed { card.startedAt = thread.startedAt }
        if settings.showLanguageIcon, let language {
            card.largeImage = iconBase + language.icon + ".png"
            card.largeText = clip("Working in \(language.name)")
            card.smallImage = appIcon
            card.smallText = "T3 Code"
        }
        let badge = thread.action == .waitingForYou ? "waiting" : thread.action == .idle ? "idle" : "working"
        if artKeys.contains(badge) {
            card.smallImage = badge
            card.smallText = badge.capitalized
        }
        if settings.showRepositoryButton { card.repositoryURL = Repository.webURL(root: thread.workspaceRoot) }
        return card
    }

    /// Fills a template and drops empty parts between "·". Nil if nothing is left.
    private static func fill(_ template: String, _ values: [String: String]) -> String? {
        let parts = template.components(separatedBy: "·").map { part -> String in
            // One pass, so a project named "{branch}" is shown as is, not expanded.
            var output = "", rest = part[...]
            while let open = rest.firstIndex(of: "{") {
                output += rest[..<open]
                rest = rest[open...]
                if let close = rest.firstIndex(of: "}"), let value = values[String(rest[...close])] {
                    output += value
                    rest = rest[rest.index(after: close)...]
                } else {
                    output += "{"
                    rest = rest.dropFirst()
                }
            }
            return (output + rest).trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Discord accepts 2 to 128 bytes per line.
    static func clip(_ text: String) -> String {
        if text.utf8.count <= 128 { return text.count < 2 ? text + "\u{200B}\u{200B}" : text }
        var output = text
        while output.utf8.count > 125 { output.removeLast() }
        return output + "…"
    }
}

enum Repository {
    /// The https address of the "origin" remote, without credentials. Nil if it isn't a web host.
    static func webURL(root: String) -> String? {
        guard !root.isEmpty,
              let config = try? String(contentsOfFile: root + "/.git/config", encoding: .utf8) else { return nil }
        var inOrigin = false
        for line in config.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("[") { inOrigin = line == "[remote \"origin\"]" }
            if inOrigin, line.hasPrefix("url"), let equals = line.firstIndex(of: "=") {
                return normalize(line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    static func normalize(_ remote: String) -> String? {
        var text = remote
        if !text.contains("://"), let at = text.firstIndex(of: "@"), let colon = text[at...].firstIndex(of: ":") {
            text = "ssh://" + text[..<colon] + "/" + text[text.index(after: colon)...]
        }
        guard let parts = URLComponents(string: text), let host = parts.host, host.contains("."),
              ["https", "http", "ssh", "git"].contains(parts.scheme ?? "") else { return nil }
        var path = parts.path
        if path.hasSuffix(".git") { path.removeLast(4) }
        let url = "https://\(host)\(path)"
        return path.count > 1 && url.utf8.count <= 512 ? url : nil
    }
}
