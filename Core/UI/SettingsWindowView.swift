import SwiftUI

public struct SettingsWindowView: View {
    @ObservedObject private var coordinator: ClackinatorCoordinator

    public init(coordinator: ClackinatorCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                permissionSection
                soundSection
                behaviorSection
                statusSection
                footer
            }
            .padding(24)
        }
        .frame(minWidth: 520, idealWidth: 560, minHeight: 540)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.16, blue: 0.18).opacity(0.16),
                    Color(red: 0.06, green: 0.11, blue: 0.16).opacity(0.08),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Clackinator")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("Mechanical keyboard sounds for your Mac.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: coordinator.menuBarSymbolName)
                    .font(.system(size: 34))
                    .foregroundStyle(.teal)
                    .padding(14)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            Text(coordinator.statusSummary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var permissionSection: some View {
        SettingsCard(title: "Keyboard Access", subtitle: coordinator.permissionGuidance) {
            Text(coordinator.copyDescription)
                .font(.caption.weight(.medium))
            Text("Input Monitoring lets Clackinator play sounds in other apps. Key presses are processed on this Mac and never saved.")
                .font(.callout)
            HStack {
                if coordinator.permissionStatus == .unknown && coordinator.canRequestAccess {
                    Button("Request Access") { coordinator.requestKeyboardAccess() }
                } else if coordinator.canRequestAccess {
                    Button("Open Input Monitoring") { coordinator.openPrivacySettings() }
                }
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                Spacer()
                Button("Reconnect") { coordinator.reconnect() }
            }
        }
    }

    private var soundSection: some View {
        SettingsCard(title: "Sound Packs", subtitle: "Choose a preset or import your own recording.") {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Built-In").font(.headline)
                    Spacer()
                    Button("Preview") { coordinator.previewSelectedSoundPack() }
                        .disabled(!coordinator.isEnabled || coordinator.masterVolume == 0)
                }

                ForEach(coordinator.builtInSoundPacks) { pack in
                    Button {
                        coordinator.selectedSoundPackID = pack.id
                    } label: {
                        packCard(pack: pack, secondaryLine: pack.summary)
                    }
                    .buttonStyle(.plain)
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Custom Packs")
                        .font(.headline)

                    if coordinator.customSoundPacks.isEmpty {
                        Text("Import an MP3, M4A, WAV, or AIFF clip. Sounds come from the first 10 seconds.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(coordinator.customSoundPacks) { pack in
                            HStack(alignment: .top, spacing: 12) {
                                Button {
                                    coordinator.selectedSoundPackID = pack.id
                                } label: {
                                    packCard(pack: pack, secondaryLine: pack.sourceFilename ?? pack.summary)
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .trailing, spacing: 8) {
                                    Button("Preview") {
                                        coordinator.selectedSoundPackID = pack.id
                                        coordinator.previewSelectedSoundPack()
                                    }
                                    .buttonStyle(.link)
                                    .disabled(!coordinator.isEnabled || coordinator.masterVolume == 0)

                                    Button("Delete", role: .destructive) {
                                        coordinator.deleteCustomSoundPack(id: pack.id)
                                    }
                                }
                            }
                        }
                    }
                }

                if let soundPackErrorMessage = coordinator.soundPackErrorMessage {
                    Text(soundPackErrorMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Button("Import Audio…") {
                        coordinator.importCustomSoundPack()
                    }
                    .buttonStyle(.bordered)

                    Button("Preview Selected Pack") {
                        coordinator.previewSelectedSoundPack()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!coordinator.isEnabled || coordinator.masterVolume == 0)

                    Spacer()
                }
            }
        }
    }

    private var behaviorSection: some View {
        SettingsCard(title: "Behavior", subtitle: "Preferences are saved on this Mac.") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Enable keyboard sounds", isOn: $coordinator.isEnabled)
                Toggle("Launch at login", isOn: $coordinator.launchAtLoginEnabled)
                    .disabled(!ClackinatorLifecycle.allowsLoginItem)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Master Volume")
                        Spacer()
                        Text("\(Int(coordinator.masterVolume * 100))%")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    Slider(value: $coordinator.masterVolume, in: 0...1)
                }

                if let launchAtLoginError = coordinator.launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var statusSection: some View {
        SettingsCard(title: "Troubleshooting", subtitle: "Preview checks audio only. To test background input, click Reconnect, press Tab in another app, then check Status here. Secure input may block events.") {
            VStack(alignment: .leading, spacing: 10) {
                runtimeRow(label: "Channel", value: coordinator.channel.displayName)
                runtimeRow(label: "Backend", value: coordinator.backendSummary)
                runtimeRow(label: "Status", value: coordinator.statusSummary)
            }
        }
    }

    private var footer: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("No analytics or cloud sync.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Link("Privacy Policy", destination: URL(string: "https://github.com/reuben-roy/Clackinator/blob/main/docs/privacy.md")!)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(coordinator.hasCompletedOnboarding ? "Close" : "Finish Setup") {
                coordinator.finishOnboarding()
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    private func packCard(pack: SoundPack, secondaryLine: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: coordinator.selectedSoundPackID == pack.id ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(coordinator.selectedSoundPackID == pack.id ? .teal : .secondary)
                .font(.title3)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(pack.name)
                        .font(.headline)
                        .foregroundStyle(.primary)

                    if pack.isCustom {
                        Text("Custom")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                }

                Text(secondaryLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(coordinator.selectedSoundPackID == pack.id ? Color.teal.opacity(0.12) : Color.primary.opacity(0.03))
        )
    }

    private func runtimeRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .fontWeight(.semibold)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
        }
    }

}

private struct SettingsCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.weight(.semibold))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            content
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.05), lineWidth: 1)
        )
    }
}
