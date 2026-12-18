import AppKit
import SwiftUI

public struct MenuBarContentView<Extra: View>: View {
    @ObservedObject private var coordinator: ClackinatorCoordinator

    private let extra: Extra

    public init(coordinator: ClackinatorCoordinator, @ViewBuilder extra: () -> Extra = { EmptyView() }) {
        self.extra = extra()
        self.coordinator = coordinator
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Clackinator")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text(coordinator.statusSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Settings") {
                    coordinator.presentSettings()
                }
                .buttonStyle(.link)
            }

            Toggle("Enable keyboard sounds", isOn: $coordinator.isEnabled)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Sound Pack")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Preview") {
                        coordinator.previewSelectedSoundPack()
                    }
                    .buttonStyle(.link)
                    .disabled(!coordinator.isEnabled || coordinator.masterVolume == 0)
                }

                Picker("Sound Pack", selection: $coordinator.selectedSoundPackID) {
                    ForEach(coordinator.availableSoundPacks) { pack in
                        Text(pack.name).tag(pack.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Volume")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text("\(Int(coordinator.masterVolume * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Slider(value: $coordinator.masterVolume, in: 0...1)
            }

            Toggle("Launch at login", isOn: $coordinator.launchAtLoginEnabled)
                .disabled(!ClackinatorLifecycle.allowsLoginItem)

            if coordinator.permissionStatus != .granted {
                permissionCard
            }

            if let launchAtLoginError = coordinator.launchAtLoginError {
                Text(launchAtLoginError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            extra

            Divider()

            HStack {
                Button("Reconnect") {
                    coordinator.reconnect()
                }

                Spacer()

                Button("Quit") {
                    coordinator.shutdown()
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(16)
        .frame(width: 320)
    }

    @ViewBuilder
    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(coordinator.permissionStatus.title)
                .font(.subheadline.weight(.semibold))
            Text(coordinator.permissionGuidance)
                .font(.caption)
                .foregroundStyle(.secondary)

            if !coordinator.canRequestAccess {
                Text(coordinator.copyDescription).font(.caption)
            } else if coordinator.permissionStatus == .unknown {
                Button("Request Access") { coordinator.requestKeyboardAccess() }
            } else {
                Button("Open Input Monitoring") { coordinator.openPrivacySettings() }
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
