import Foundation
import Observation
import PresenceCore
import ServiceManagement

enum SettingsStore {
    private static let key = "settings"

    static func load() -> PresenceSettings {
        // The suite name keeps --preview and the app on the same settings.
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(PresenceSettings.self, from: data) else { return PresenceSettings() }
        return settings
    }

    static func save(_ settings: PresenceSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: "io.github.cosmo965.agent-presence.settings") ?? .standard
    }
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var settings = SettingsStore.load() {
        didSet {
            guard settings != oldValue else { return }
            SettingsStore.save(settings)
            wake()
        }
    }
    private(set) var status = PresenceStatus()
    private(set) var projects: [ProjectRef] = []
    private(set) var loginItemError: String?
    private(set) var launchesAtLogin = SMAppService.mainApp.status == .enabled

    @ObservationIgnored private let worker = PresenceWorker()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var pause: Task<Void, Error>?

    func start() {
        guard loop == nil else { return }
        keepLoginItem()
        loop = Task {
            while !Task.isCancelled {
                let used = settings
                let result = await worker.tick(used)
                if result != status { status = result }
                // A change made while that tick ran gets its own tick right away.
                if used != settings { continue }
                let pause = Task { try await Task.sleep(for: .seconds(3)) }
                self.pause = pause
                _ = try? await pause.value
            }
        }
    }

    private func wake() { pause?.cancel() }

    func reloadProjects() {
        let store = T3Store(home: settings.t3Home)
        Task {
            projects = await Task.detached { (try? store.projects()) ?? [] }.value
        }
    }

    /// Registers the app again if macOS lost it. One you switched off in System Settings reads as
    /// `.requiresApproval` and stays off.
    private func keepLoginItem() {
        let installed = Bundle.main.bundleURL.deletingLastPathComponent().lastPathComponent == "Applications"
        guard installed, settings.openAtLogin else { return }
        let status = SMAppService.mainApp.status
        if status == .notRegistered || status == .notFound { setLaunchesAtLogin(true) }
    }

    func setLaunchesAtLogin(_ on: Bool) {
        settings.openAtLogin = on
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginItemError = nil
        } catch {
            loginItemError = "macOS refused: \(error.localizedDescription) You can add the app in System Settings → General → Login Items."
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval {
            loginItemError = "Allow Agent Presence in System Settings → General → Login Items."
        }
    }
}
