import AppKit
import PresenceCore
import SwiftUI

@main
enum Main {
    // Not async: the app's run loop would then occupy the main actor and no task could run on it.
    @MainActor
    static func main() {
        guard CommandLine.arguments.contains("--preview") else { return AgentPresenceApp.main() }
        Task {
            await printPreview()
            exit(0)
        }
        dispatchMain()
    }

    /// Prints the card for the current state. Never contacts Discord.
    private static func printPreview() async {
        var settings = SettingsStore.load()
        settings.enabled = true
        settings.clientID = ""
        let status = await PresenceWorker().tick(settings)
        print("T3 Code: \(status.t3)")
        guard let card = status.card else { return print("No card") }
        if let name = card.name { print(name) }
        print(card.details)
        if let state = card.state { print(state) }
        if let start = card.startedAt { print("\(Int(Date().timeIntervalSince(start)))s elapsed") }
        if let image = card.largeImage { print("Image: \(image)") }
        if let url = card.repositoryURL { print("Button: \(url)") }
    }
}

struct AgentPresenceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: model)
        } label: {
            Image(systemName: model.settings.enabled
                ? "antenna.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                .accessibilityLabel("Agent Presence, \(model.settings.enabled ? "on" : "off")")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if Self.isSecondCopy { exit(0) }
        AppModel.shared.start()
        if !AppModel.shared.settings.hasValidClientID { SettingsWindow.show() }
    }

    /// Another copy, perhaps in another folder, is already running. Two would fight over the card.
    private static var isSecondCopy: Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        func order(_ app: NSRunningApplication) -> (Date, pid_t) { (app.launchDate ?? .distantPast, app.processIdentifier) }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .contains { $0 != .current && !$0.isTerminated && order($0) < order(.current) }
    }

    // Opening the app again from Finder or Spotlight shows its settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        SettingsWindow.show()
        return false
    }
}
