import PresenceCore
import SwiftUI

struct MenuPanel: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $model.settings.enabled) {
                Text("Rich Presence").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)

            if model.settings.enabled {
                CardPreview(card: model.status.card)
                VStack(alignment: .leading, spacing: 6) {
                    StatusRow(name: "Discord", status: model.status.discord.label)
                    StatusRow(name: "T3 Code", status: model.status.t3.label)
                }
                if model.status.discord == .needsClientID {
                    Button("Finish setup…") { SettingsWindow.show() }.buttonStyle(.borderedProminent)
                }
            } else {
                Text("Nothing is shared with Discord.").foregroundStyle(.secondary)
            }

            Divider()
            HStack {
                Button("Settings…") { SettingsWindow.show() }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 300)
    }
}

struct CardPreview: View {
    let card: Card?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let card {
                if let image = card.largeImage.flatMap({ URL(string: $0) }), image.scheme == "https" {
                    AsyncImage(url: image) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let name = card.name { Text(name).fontWeight(.semibold) }
                    Text(card.details)
                    if let state = card.state { Text(state) }
                    if let start = card.startedAt {
                        Text("\(Text(start, style: .timer)) elapsed").monospacedDigit().foregroundStyle(.secondary)
                    }
                    if let url = card.repositoryURL {
                        Text("Button: \(url)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Nothing to show right now").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct StatusRow: View {
    let name: String
    let status: (text: String, color: Color)

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(status.color).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(name)
            Spacer()
            Text(status.text).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
        .font(.callout)
    }
}

extension PresenceStatus.Discord {
    var label: (text: String, color: Color) {
        switch self {
        case .off: ("Off", .gray)
        case .needsClientID: ("Needs application ID", .orange)
        case .notRunning: ("Not running", .gray)
        case .connected: ("Connected", .green)
        case .failed(let message): (message, .red)
        }
    }
}

extension PresenceStatus.T3 {
    var label: (text: String, color: Color) {
        switch self {
        case .closed: ("Not running", .gray)
        case .running: ("Running", .green)
        case .unreadable: ("Can't read this version", .red)
        }
    }
}
