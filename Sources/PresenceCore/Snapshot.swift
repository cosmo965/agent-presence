import Foundation

public enum AgentAction: Equatable, Sendable {
    case thinking, cooking, waitingForYou, idle

    var text: String {
        switch self {
        case .thinking: "Thinking... 🧠"
        case .cooking: "Cooking... 🔥"
        // The agent has stopped either way. The badge tells them apart.
        case .waitingForYou, .idle: "Idle 🤔"
        }
    }

    /// Maps T3 Code's item type to an action. Nil means the item says nothing about the work.
    static func from(type: String) -> AgentAction? {
        switch type {
        case "reasoning", "user_message", "proposed_plan", "compaction": .thinking
        case "assistant_message", "command_execution", "file_change", "file_search", "web_search",
             "subagent", "dynamic_tool": .cooking
        default: nil
        }
    }
}

/// One thread's current state, as read from T3 Code. Holds private values; only CardBuilder decides what leaves.
public struct ThreadActivity: Equatable, Sendable {
    public var projectID: String
    public var project: String
    public var workspaceRoot: String
    public var title: String
    public var branch: String?
    public var model: String
    public var action: AgentAction
    /// Most recently edited file in this run.
    public var file: String?
    public var startedAt: Date

    public init(projectID: String, project: String, workspaceRoot: String, title: String,
                branch: String?, model: String, action: AgentAction, file: String?, startedAt: Date) {
        self.projectID = projectID
        self.project = project
        self.workspaceRoot = workspaceRoot
        self.title = title
        self.branch = branch
        self.model = model
        self.action = action
        self.file = file
        self.startedAt = startedAt
    }
}

public struct ProjectRef: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
}

public struct Snapshot: Equatable, Sendable {
    /// Running threads in visible projects, newest run first. Subagents are counted, not listed.
    public var active: [ThreadActivity]
    public var runningSubagents: Int
    /// The last thread that finished. `startedAt` is when it finished.
    public var lastFinished: ThreadActivity?

    public init(active: [ThreadActivity], runningSubagents: Int = 0, lastFinished: ThreadActivity? = nil) {
        self.active = active
        self.runningSubagents = runningSubagents
        self.lastFinished = lastFinished
    }

    /// A thread waiting for you wins, then the newest run.
    public var featured: ThreadActivity? {
        active.first { $0.action == .waitingForYou } ?? active.first
    }
}
