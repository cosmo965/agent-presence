import Foundation
import SQLite3

public enum T3Error: Error, Equatable {
    case database(String)
}

/// Reads T3 Code's local state. The database layout is internal to T3 Code, so every query lives
/// here. It is opened read-only and closed after each read, which never blocks T3 Code.
public struct T3Store: Sendable {
    public let userdata: URL

    public init(home: String) {
        let base = home.isEmpty ? "~/.t3" : home
        userdata = URL(fileURLWithPath: (base as NSString).expandingTildeInPath)
            .appendingPathComponent("userdata")
    }

    /// True while the T3 Code server that owns this folder is alive. The file outlives a crash or a
    /// shutdown, and after a restart its process number can belong to anything. So the process
    /// must also have started before the server wrote the file.
    public var isRunning: Bool {
        guard let data = try? Data(contentsOf: userdata.appendingPathComponent("server-runtime.json")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pid = json["pid"] as? Int32, pid > 0 else { return false }
        guard kill(pid, 0) == 0 || errno == EPERM else { return false }
        guard let written = (json["startedAt"] as? String).flatMap(Self.parseDate),
              let started = Self.startDate(of: pid) else { return true }
        return started <= written.addingTimeInterval(5)
    }

    private static func startDate(of pid: Int32) -> Date? {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let time = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000)
    }

    public func projects() throws -> [ProjectRef] {
        let db = try open()
        defer { sqlite3_close(db) }
        return try query(db, """
            SELECT project_id, title FROM projection_projects
            WHERE deleted_at IS NULL AND archived_at IS NULL ORDER BY title COLLATE NOCASE
            """).compactMap { row in
                guard let id = row[0], let title = row[1] else { return nil }
                return ProjectRef(id: id, title: title)
            }
    }

    public func snapshot(hiding hidden: Set<String>) throws -> Snapshot {
        let db = try open()
        defer { sqlite3_close(db) }

        let active = try query(db, Self.threadColumns + """
             WHERE r.status IN ('preparing', 'starting', 'running', 'waiting') AND \(Self.rootThread)
            ORDER BY r.requested_at DESC
            """)
        var threads: [ThreadActivity] = []
        var subagents = 0
        for row in active where !hidden.contains(row[2] ?? "") {
            guard let threadID = row[0], let runID = row[1] else { continue }
            threads.append(activity(row, action: try action(db, threadID, runID, runStatus: row[8] ?? ""),
                                    file: try lastEdit(db, threadID, runID), date: row[9]))
            subagents += Int(try query(db, """
                SELECT count(*) FROM orchestration_v2_projection_subagents
                WHERE thread_id = ? AND status IN ('starting', 'running', 'waiting')
                """, [threadID]).first?[0] ?? "") ?? 0
        }

        let finished = try query(db, Self.threadColumns + """
             WHERE r.status NOT IN ('queued', 'rolled_back') AND r.completed_at IS NOT NULL AND \(Self.rootThread)
            ORDER BY r.completed_at DESC LIMIT 50
            """).first { !hidden.contains($0[2] ?? "") }
        return Snapshot(
            active: threads, runningSubagents: subagents,
            lastFinished: finished.map { row in
                activity(row, action: .idle, file: nil, date: row[10])
            })
    }

    // MARK: Queries

    private static let rootThread = """
        t.deleted_at IS NULL
        AND coalesce(json_extract(t.payload_json, '$.lineage.relationshipToParent'), '') <> 'subagent'
        """

    private static let threadColumns = """
        SELECT r.thread_id, r.run_id, t.project_id, p.title, p.workspace_root, t.title,
               json_extract(t.payload_json, '$.branch'),
               json_extract(r.payload_json, '$.modelSelection.model'),
               r.status, coalesce(json_extract(r.payload_json, '$.startedAt'), r.requested_at), r.completed_at
        FROM orchestration_v2_projection_runs r
        JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id
        LEFT JOIN projection_projects p ON p.project_id = t.project_id
        """

    private func activity(_ row: [String?], action: AgentAction, file: String?, date: String?) -> ThreadActivity {
        ThreadActivity(
            projectID: row[2] ?? "", project: row[3] ?? "", workspaceRoot: row[4] ?? "", title: row[5] ?? "",
            branch: row[6], model: ModelName.pretty(row[7] ?? ""), action: action, file: file,
            startedAt: date.flatMap(Self.parseDate) ?? Date())
    }

    private func action(_ db: OpaquePointer, _ thread: String, _ run: String, runStatus: String) throws -> AgentAction {
        // auth_refresh is handled by T3 Code itself, so it is not you being waited on.
        if try !query(db, """
            SELECT 1 FROM orchestration_v2_projection_runtime_requests
            WHERE thread_id = ? AND status = 'pending' AND kind <> 'auth_refresh' LIMIT 1
            """, [thread]).isEmpty { return .waitingForYou }
        if runStatus == "preparing" || runStatus == "starting" { return .thinking }
        if runStatus == "waiting" { return .cooking } // on subagents or background commands
        let items = try query(db, """
            SELECT type FROM orchestration_v2_projection_turn_items
            WHERE run_id = ? ORDER BY ordinal DESC LIMIT 8
            """, [run])
        return items.lazy.compactMap { AgentAction.from(type: $0[0] ?? "") }.first ?? .thinking
    }

    private func lastEdit(_ db: OpaquePointer, _ thread: String, _ run: String) throws -> String? {
        try query(db, """
            SELECT json_extract(payload_json, '$.fileName') FROM orchestration_v2_projection_turn_items
            WHERE thread_id = ? AND run_id = ? AND type = 'file_change' ORDER BY ordinal DESC LIMIT 1
            """, [thread, run]).first?[0]
    }

    private func open() throws -> OpaquePointer {
        var db: OpaquePointer?
        let path = userdata.appendingPathComponent("statev2.sqlite").path
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            throw T3Error.database("Can't open T3 Code's database")
        }
        sqlite3_busy_timeout(db, 500)
        return db
    }

    private func query(_ db: OpaquePointer, _ sql: String, _ values: [String] = []) throws -> [[String?]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw T3Error.database(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in values.enumerated() {
            sqlite3_bind_text(statement, Int32(index + 1), value, -1, transient)
        }
        var rows: [[String?]] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                rows.append((0..<sqlite3_column_count(statement)).map { column in
                    sqlite3_column_text(statement, column).map { String(cString: $0) }
                })
            case SQLITE_DONE: return rows
            default: throw T3Error.database(String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    static func parseDate(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }
}

enum ModelName {
    /// "claude-opus-5-6" becomes "Opus 5.6"; "gpt-5.5-codex" becomes "GPT-5.5 Codex".
    static func pretty(_ id: String) -> String {
        let slug = id.split(separator: "/").last.map(String.init) ?? id
        var words: [String] = []
        for part in slug.split(separator: "-").map(String.init) {
            let numeric = part.allSatisfy(\.isNumber)
            if numeric, part.count >= 6 { continue } // release date
            if numeric, let last = words.last, last.allSatisfy(\.isNumber) {
                words[words.count - 1] = "\(last).\(part)"
            } else if part.lowercased() == "gpt" {
                words.append("GPT")
            } else if words == ["GPT"], part.first?.isNumber == true {
                words = ["GPT-\(part)"]
            } else {
                words.append(part.prefix(1).uppercased() + part.dropFirst())
            }
        }
        // Opus, Sonnet and so on are clear without the brand. "GPT" and "Gemini" are the name itself.
        if words.count > 1, words[0] == "Claude" { words.removeFirst() }
        return words.joined(separator: " ")
    }
}
