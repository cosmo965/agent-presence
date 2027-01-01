import Foundation
import Testing
@testable import PresenceCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func thread(_ action: AgentAction = .cooking, project: String = "my-game", file: String? = "/Users/me/secret/Main.luau",
                    started: Date = now) -> ThreadActivity {
    ThreadActivity(projectID: project, project: project, workspaceRoot: "", title: "Secret title", branch: "secret-branch",
                   model: "Opus 5.6", action: action, file: file, startedAt: started)
}

private func makeCard(_ snapshot: Snapshot, art: Set<String> = [], _ change: (inout PresenceSettings) -> Void = { _ in }) -> Card? {
    var settings = PresenceSettings()
    change(&settings)
    return CardBuilder.card(for: snapshot, settings: settings, artKeys: art, now: now)
}

@Test func defaultCardLooksLikeVSCode() throws {
    let card = try #require(makeCard(Snapshot(active: [thread()])))
    #expect(card.name == "T3 Code")
    #expect(card.details == "Cooking... 🔥")
    #expect(card.state == "my-game · Opus 5.6")
    #expect(card.startedAt == now)
    #expect(card.largeImage?.hasSuffix("/luau.png") == true)
    #expect(card.smallImage == CardBuilder.appIcon)
}

@Test func privateValuesStayOutByDefaultEvenInCustomText() throws {
    let card = try #require(makeCard(Snapshot(active: [thread()])) {
        $0.detailsTemplate = "{action} {file} · {thread}"
        $0.stateTemplate = "{branch} · {project}"
    })
    let sent = String(decoding: try JSONSerialization.data(withJSONObject: card.payload), as: UTF8.self)
    #expect(!sent.localizedCaseInsensitiveContains("secret"))
    #expect(!sent.contains("Main.luau"))
    #expect(card.state == "my-game")
}

@Test func optInsShowTheirValueButNeverThePath() throws {
    let card = try #require(makeCard(Snapshot(active: [thread()])) {
        $0.showFileName = true
        $0.showBranch = true
        $0.showThreadTitle = true
    })
    #expect(card.details == "Cooking... 🔥")
    #expect(card.state == "my-game · Secret title · Main.luau · secret-branch · Opus 5.6")
}

@Test func threadWaitingForYouComesFirst() throws {
    let snapshot = Snapshot(active: [thread(project: "a"), thread(.waitingForYou, project: "b")], runningSubagents: 2)
    let card = try #require(makeCard(snapshot))
    #expect(card.details == "Idle 🤔")
    #expect(card.state == "b · Opus 5.6 · +3 agents")
}

@Test func idleCardHidesAfterItsTime() {
    func after(_ seconds: Double, idle: Int = 10) -> String? {
        makeCard(Snapshot(active: [], lastFinished: thread(.idle, file: nil, started: now.addingTimeInterval(-seconds)))) {
            $0.idleMinutes = idle
        }?.details
    }
    #expect(after(5) == "Idle 🤔")
    #expect(after(601) == nil)
    #expect(after(5, idle: 0) == nil)
}

@Test func badgesAreOnlyUsedWhenUploaded() {
    let snapshot = Snapshot(active: [thread(.thinking, file: nil)])
    #expect(makeCard(snapshot)?.largeImage == CardBuilder.appIcon)
    #expect(makeCard(snapshot)?.smallImage == nil)
    #expect(makeCard(snapshot, art: ["working"])?.smallImage == "working")
}

@Test func emptyTitleFallsBackToTheApplicationName() {
    let card = makeCard(Snapshot(active: [thread()])) { $0.cardName = " " }
    #expect(card?.payload["name"] == nil)
}

@Test func projectNamesAreNotExpandedAsTemplates() {
    #expect(makeCard(Snapshot(active: [thread(project: "{model}")]))?.state == "{model} · Opus 5.6")
}

@Test func linesFitDiscordsLimit() {
    #expect(CardBuilder.clip(String(repeating: "é", count: 200)).utf8.count <= 128)
    #expect(CardBuilder.clip("x").count >= 2)
}

@Test(arguments: [
    ("claude-opus-5-6", "Opus 5.6"), ("claude-sonnet-5-5", "Sonnet 5.5"), ("gemini-3-pro", "Gemini 3 Pro"), ("gpt-5.5-codex", "GPT-5.5 Codex"),
    ("claude-haiku-4-5-20251001", "Haiku 4.5"), ("openai/gpt-5.5", "GPT-5.5"), ("", ""),
])
func modelNames(id: String, expected: String) { #expect(ModelName.pretty(id) == expected) }

@Test(arguments: [
    ("git@github.com:me/repo.git", "https://github.com/me/repo"),
    ("https://user:token@github.com/me/repo.git", "https://github.com/me/repo"),
    ("ssh://git@gitlab.com:22/me/repo.git", "https://gitlab.com/me/repo"),
    ("/Users/me/repo", nil), ("file:///Users/me/repo", nil),
] as [(String, String?)])
func repositoryLinksDropCredentials(remote: String, expected: String?) { #expect(Repository.normalize(remote) == expected) }

@Test func itemsMapToThinkingOrCooking() {
    #expect(AgentAction.from(type: "reasoning")?.text == "Thinking... 🧠")
    #expect(AgentAction.from(type: "file_change")?.text == "Cooking... 🔥")
    #expect(AgentAction.from(type: "checkpoint") == nil)
}

@Test func olderSettingsKeepNewDefaults() throws {
    let settings = try JSONDecoder().decode(PresenceSettings.self, from: Data(#"{"showModel":false}"#.utf8))
    #expect(!settings.showModel && settings.showProject && !settings.showFileName)
}
