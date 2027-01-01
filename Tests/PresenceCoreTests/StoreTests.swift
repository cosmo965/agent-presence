import Foundation
import SQLite3
import Testing
@testable import PresenceCore

/// A throwaway T3 Code data folder with just the columns T3Store reads.
struct Fixture {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("presence-\(UUID().uuidString)")
    var store: T3Store { T3Store(home: home.path) }

    init(_ rows: String = "") throws {
        let userdata = home.appendingPathComponent("userdata")
        try FileManager.default.createDirectory(at: userdata, withIntermediateDirectories: true)
        var db: OpaquePointer?
        sqlite3_open(userdata.appendingPathComponent("statev2.sqlite").path, &db)
        defer { sqlite3_close(db) }
        let sql = """
            CREATE TABLE projection_projects(project_id, title, workspace_root, deleted_at, archived_at);
            CREATE TABLE orchestration_v2_projection_threads(thread_id, project_id, title, deleted_at, payload_json);
            CREATE TABLE orchestration_v2_projection_runs(run_id, thread_id, status, requested_at, completed_at, payload_json);
            CREATE TABLE orchestration_v2_projection_subagents(thread_id, status);
            CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id, kind, status);
            CREATE TABLE orchestration_v2_projection_turn_items(thread_id, run_id, ordinal, type, payload_json);
            INSERT INTO projection_projects VALUES ('p1','Game','/g',NULL,NULL),('p2','Client work','/c',NULL,NULL);
            INSERT INTO orchestration_v2_projection_threads VALUES
              ('t1','p1','One',NULL,'{"branch":"main","lineage":{"relationshipToParent":null}}'),
              ('t2','p2','Two',NULL,'{"lineage":{"relationshipToParent":null}}'),
              ('child','p1','Child',NULL,'{"lineage":{"relationshipToParent":"subagent"}}');
            INSERT INTO orchestration_v2_projection_runs VALUES
              ('r1','t1','running','2027-01-01T07:00:00.000Z',NULL,'{"modelSelection":{"model":"claude-opus-5-6"},"startedAt":"2027-01-01T07:00:01.000Z"}'),
              ('r2','t2','running','2027-01-01T08:00:00.000Z',NULL,'{"modelSelection":{"model":"gpt-5.5"}}'),
              ('r3','child','running','2027-01-01T09:00:00.000Z',NULL,'{}');
            INSERT INTO orchestration_v2_projection_subagents VALUES ('t1','running'),('t1','completed');
            INSERT INTO orchestration_v2_projection_turn_items VALUES
              ('t1','r1',1,'file_change','{"fileName":"/g/Main.luau"}'),
              ('t1','r1',2,'command_execution','{}'),
              ('t1','r1',3,'checkpoint','{}');
            \(rows)
            """
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    }
}

@Test func readsRunningThreadsAndCountsSubagentsSeparately() throws {
    let snapshot = try Fixture().store.snapshot(hiding: [])
    #expect(snapshot.active.map(\.project) == ["Client work", "Game"])
    #expect(snapshot.runningSubagents == 1)
    let game = try #require(snapshot.active.last)
    #expect(game.action == .cooking)
    #expect(game.file == "/g/Main.luau")
    #expect(game.branch == "main")
    #expect(game.model == "Opus 5.6")
    #expect(game.startedAt == T3Store.parseDate("2027-01-01T07:00:01Z"))
}

@Test func hiddenProjectsAreNeverRead() throws {
    let snapshot = try Fixture().store.snapshot(hiding: ["p2"])
    #expect(snapshot.active.map(\.project) == ["Game"])
}

@Test func pendingRequestsMeanWaiting() throws {
    let snapshot = try Fixture("""
        INSERT INTO orchestration_v2_projection_runtime_requests VALUES
          ('t1','user_input','pending'),('t2','auth_refresh','pending');
        """).store.snapshot(hiding: [])
    #expect(snapshot.active.map(\.action) == [.thinking, .waitingForYou])
}

@Test func lastFinishedRunIsReported() throws {
    let snapshot = try Fixture("""
        UPDATE orchestration_v2_projection_runs SET status = 'completed', completed_at = '2027-01-01T10:00:00.000Z';
        """).store.snapshot(hiding: ["p2"])
    #expect(snapshot.active.isEmpty)
    #expect(snapshot.lastFinished?.project == "Game")
    #expect(snapshot.lastFinished?.action == .idle)
}

@Test func unknownLayoutThrowsInsteadOfGuessing() throws {
    let fixture = try Fixture("DROP TABLE orchestration_v2_projection_turn_items;")
    #expect(throws: T3Error.self) { try fixture.store.snapshot(hiding: []) }
}

@Test func runningNeedsALiveServer() throws {
    let fixture = try Fixture()
    #expect(!fixture.store.isRunning)
    let file = fixture.store.userdata.appendingPathComponent("server-runtime.json")
    try Data(#"{"pid":\#(getpid())}"#.utf8).write(to: file)
    #expect(fixture.store.isRunning)
    try Data(#"{"pid":99999999}"#.utf8).write(to: file)
    #expect(!fixture.store.isRunning)
}

@Test func aProcessNumberReusedAfterARestartIsNotTheServer() throws {
    let fixture = try Fixture()
    let file = fixture.store.userdata.appendingPathComponent("server-runtime.json")
    try Data(#"{"pid":\#(getpid()),"startedAt":"2020-01-01T00:00:00.000Z"}"#.utf8).write(to: file)
    #expect(!fixture.store.isRunning)
    let now = Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    try Data(#"{"pid":\#(getpid()),"startedAt":"\#(now)"}"#.utf8).write(to: file)
    #expect(fixture.store.isRunning)
}

@Test func oneUnreadableSettingKeepsTheRest() throws {
    let saved = Data(#"{"clientID":"123456789012345678","idleMinutes":"soon","showModel":false}"#.utf8)
    let settings = try JSONDecoder().decode(PresenceSettings.self, from: saved)
    #expect(settings.clientID == "123456789012345678")
    #expect(settings.idleMinutes == 10)
    #expect(!settings.showModel)
    #expect(settings.openAtLogin)
}
