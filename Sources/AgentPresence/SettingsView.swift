import AppKit
import PresenceCore
import SwiftUI

@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let created = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: .shared)))
            created.title = "Agent Presence Settings"
            created.styleMask = [.titled, .closable, .resizable]
            created.setContentSize(NSSize(width: 480, height: 640))
            created.isReleasedWhenClosed = false
            created.center()
            window = created
        }
        AppModel.shared.reloadProjects()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                TextField("Application ID", text: $model.settings.clientID, prompt: Text("18 or 19 digits"))
                    .onChange(of: model.settings.clientID) { _, value in
                        let digits = value.filter { $0.isASCII && $0.isNumber }
                        if digits != value { model.settings.clientID = digits }
                    }
                TextField("Card title", text: $model.settings.cardName, prompt: Text("Application name"))
                Link("Open the Discord Developer Portal", destination: URL(string: "https://discord.com/developers/applications")!)
            } header: {
                Text("Discord")
            } footer: {
                Text("Create an application there, then copy its Application ID.")
                    .foregroundStyle(.secondary)
            }

            Section("General") {
                Toggle("Share Rich Presence", isOn: $model.settings.enabled)
                Toggle("Open at login", isOn: Binding(
                    get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) }))
                if let error = model.loginItemError { Text(error).foregroundStyle(.red) }
                Picker("Keep the Idle card for", selection: $model.settings.idleMinutes) {
                    Text("Hide right away").tag(0)
                    ForEach([5, 10, 30, 60], id: \.self) { Text("\($0) minutes").tag($0) }
                }
            }

            Section("On the card") {
                Toggle("Project name", isOn: $model.settings.showProject)
                Toggle("Model", isOn: $model.settings.showModel)
                Toggle("Elapsed time", isOn: $model.settings.showElapsed)
                Toggle("Number of other agents", isOn: $model.settings.showAgentCount)
                Toggle("Language icon", isOn: $model.settings.showLanguageIcon)
            }

            Section {
                Toggle("File name", isOn: $model.settings.showFileName)
                Toggle("Branch", isOn: $model.settings.showBranch)
                Toggle("Thread title", isOn: $model.settings.showThreadTitle)
                Toggle("View Repository button", isOn: $model.settings.showRepositoryButton)
            } header: {
                Text("May reveal private work")
            } footer: {
                Text("Prompts, replies, commands, code and full paths are never sent.").foregroundStyle(.secondary)
            }

            Section {
                if model.projects.isEmpty { Text("No projects found").foregroundStyle(.secondary) }
                ForEach(model.projects) { project in
                    Toggle(project.title, isOn: Binding(
                        get: { !model.settings.hiddenProjectIDs.contains(project.id) },
                        set: { visible in
                            if visible { model.settings.hiddenProjectIDs.remove(project.id) }
                            else { model.settings.hiddenProjectIDs.insert(project.id) }
                        }))
                }
            } header: {
                Text("Projects")
            } footer: {
                Text("Work in a project that is off never appears on the card.").foregroundStyle(.secondary)
            }

            Section {
                TextField("First line", text: $model.settings.detailsTemplate, prompt: Text("{action}"))
                TextField("Second line", text: $model.settings.stateTemplate, prompt: Text("{project} · {model} · {agents}"))
                TextField("T3 Code folder", text: $model.settings.t3Home, prompt: Text("~/.t3"))
            } header: {
                Text("Advanced")
            } footer: {
                Text("Use {action}, {project}, {model}, {agents}, {language}, {file}, {branch} and {thread}. Anything turned off above stays blank.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 400)
    }
}
