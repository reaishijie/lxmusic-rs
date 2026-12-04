import SwiftUI

public struct SleepTimerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var customMinutesText: String = "20"

    private let presets: [Int] = [15, 30, 45, 60, 90]

    public init() {}

    public var body: some View {
        let s = appState.strings
        let player = appState.player

        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Label(s.sleepTimer, systemImage: "moon.zzz.fill")
                    .font(.headline)
                    .foregroundStyle(player.isSleepTimerActive ? appState.theme.accent : .primary)
                Spacer()
                if player.isSleepTimerActive {
                    Button(s.cancel, role: .destructive) {
                        player.cancelSleepTimer()
                        appState.showToast(s.sleepTimerCancelledToast)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .pointingHandCursor()
                }
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(s.close)
            }

            // Active status banner
            if let badge = player.sleepTimerBadgeText {
                HStack(spacing: 10) {
                    Image(systemName: "timer")
                        .foregroundStyle(appState.theme.accent)
                    if player.sleepTimerStopAfterTrack && player.sleepTimerEndDate == nil {
                        Text(s.sleepTimerAfterTrackToast)
                            .font(.subheadline.weight(.medium))
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(s.sleepTimerRemaining)：\(badge)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                            if player.sleepTimerFinishCurrentTrack {
                                Text(s.sleepTimerFinishCurrent)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(appState.theme.accent.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            // Preset grid
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 84), spacing: 10)],
                spacing: 10
            ) {
                ForEach(presets, id: \.self) { mins in
                    Button {
                        player.startSleepTimer(minutes: mins)
                        appState.showToast("\(s.sleepTimerSetToast)（\(mins) \(s.sleepTimerMinutesUnit)）")
                        dismiss()
                    } label: {
                        Text("\(mins) \(s.sleepTimerMinutesUnit)")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.secondary.opacity(0.12))
                            .foregroundStyle(.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .pointingHandCursor()
                }
            }

            // Custom minutes input
            HStack(spacing: 8) {
                TextField(
                    "",
                    text: $customMinutesText,
                    prompt: Text(s.sleepTimerCustomMinutes)
                )
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif

                Text(s.sleepTimerMinutesUnit)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button(s.apply) {
                    if let mins = Int(customMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)), mins > 0 {
                        player.startSleepTimer(minutes: mins)
                        appState.showToast("\(s.sleepTimerSetToast)（\(mins) \(s.sleepTimerMinutesUnit)）")
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(appState.theme.accent)
                .disabled((Int(customMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) <= 0)
                .pointingHandCursor()
            }

            Divider()

            // Option: finish current track when countdown ends
            Toggle(
                s.sleepTimerFinishCurrent,
                isOn: Binding(
                    get: { player.sleepTimerFinishCurrentTrack },
                    set: { player.sleepTimerFinishCurrentTrack = $0 }
                )
            )
            .font(.subheadline)
        }
        .padding(18)
        #if os(macOS)
        .frame(width: 340)
        #endif
    }
}
