import Foundation

public struct PresenceSettings: Codable, Equatable, Sendable {
    public var enabled = true
    /// What you chose, kept here because macOS can forget its own list of login items.
    public var openAtLogin = true
    public var clientID = ""
    /// Title of the card. Empty uses the Discord application's own name.
    public var cardName = "T3 Code"

    public var showProject = true
    public var showModel = true
    public var showElapsed = true
    public var showAgentCount = true
    public var showLanguageIcon = true

    // These can reveal private work, so they start off.
    public var showFileName = false
    public var showBranch = false
    public var showThreadTitle = false
    public var showRepositoryButton = false

    /// Minutes to keep an "Idle" card after the last run ends. 0 hides it right away.
    public var idleMinutes = 10
    /// Projects that never appear on the card.
    public var hiddenProjectIDs: Set<String> = []

    /// Custom text for each line. Empty uses the built-in layout.
    public var detailsTemplate = ""
    public var stateTemplate = ""

    /// T3 Code data folder. Empty means ~/.t3.
    public var t3Home = ""

    public init() {}

    /// A key that is missing or unreadable keeps its default, so an update never loses the others.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let stored = try? c.decodeIfPresent(T.self, forKey: key) { value = stored }
        }
        read(.openAtLogin, &openAtLogin)
        read(.enabled, &enabled)
        read(.clientID, &clientID)
        read(.cardName, &cardName)
        read(.showProject, &showProject)
        read(.showModel, &showModel)
        read(.showElapsed, &showElapsed)
        read(.showAgentCount, &showAgentCount)
        read(.showLanguageIcon, &showLanguageIcon)
        read(.showFileName, &showFileName)
        read(.showBranch, &showBranch)
        read(.showThreadTitle, &showThreadTitle)
        read(.showRepositoryButton, &showRepositoryButton)
        read(.idleMinutes, &idleMinutes)
        read(.hiddenProjectIDs, &hiddenProjectIDs)
        read(.detailsTemplate, &detailsTemplate)
        read(.stateTemplate, &stateTemplate)
        read(.t3Home, &t3Home)
    }

    public var hasValidClientID: Bool {
        (17...20).contains(clientID.count) && clientID.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
