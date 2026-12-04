import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

public struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var showScriptImporter = false
    @State private var showLegacyDirImporter = false
    @State private var showUrlImportSheet = false
    @State private var importUrlText = ""
    @State private var proxyText = ""
    @State private var syncUrlText = ""
    @State private var syncCodeText = ""
    @State private var syncServerPortText = "9527"
    @State private var syncServerAuthText = "lxmusic"
    @State private var downloadDirText = ""

    public var body: some View {
        @Bindable var state = appState
        let s = appState.strings

        Form {
            // Language Switcher
            Section(s.languageSection) {
                #if os(iOS)
                Picker(s.languageLabel, selection: Binding<AppLanguage>(
                    get: { appState.language },
                    set: { appState.setLanguage($0) }
                )) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.nativeDisplayName).tag(lang)
                    }
                }
                #else
                HStack(spacing: 10) {
                    Text(s.languageLabel)
                        .frame(width: 84, alignment: .leading)
                        .foregroundStyle(.secondary)
                    Picker("", selection: Binding<AppLanguage>(
                        get: { appState.language },
                        set: { appState.setLanguage($0) }
                    )) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.nativeDisplayName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                #endif
            }

            // 0. Original LX Music Migration
            Section {
                #if os(iOS)
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.legacyMigrationTitle)
                            .font(.headline)
                        Text(s.legacyMobileNote)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if appState.isImportingLegacy {
                        ProgressView().controlSize(.small)
                    } else {
                        Button(s.legacyChooseDir) {
                            showLegacyDirImporter = true
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
                #else
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.legacyMigrationTitle)
                            .font(.headline)
                        if let dir = appState.detectedLegacyDir {
                            Text("\(s.legacyDetectedDir)：\(dir)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        } else {
                            Text(s.legacyNotDetectedDir)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(s.legacyReadOnlyNote)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()

                    if appState.isImportingLegacy {
                        ProgressView().controlSize(.small)
                    } else {
                        if appState.detectedLegacyDir != nil {
                            Button {
                                Task { await appState.importLegacyLxData() }
                            } label: {
                                Label(s.legacyOneClickImport, systemImage: "square.and.arrow.down.on.square")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(appState.theme.accent)
                        }

                        Button(s.legacyChooseDir) {
                            showLegacyDirImporter = true
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
                #endif
            } header: {
                Text(s.legacyMigrationHeader)
            }

            // 1. Custom User APIs (Core LX Music Feature)
            Section {
                #if os(iOS)
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.userApiSection)
                            .font(.headline)
                        Text(s.userApiQuickJsDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        Button {
                            showScriptImporter = true
                        } label: {
                            Label(s.importLocalJs, systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(appState.theme.accent)

                        Button {
                            showUrlImportSheet = true
                        } label: {
                            Label(s.importFromUrl, systemImage: "link")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                #else
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.userApiSection)
                            .font(.headline)
                        Text(s.userApiQuickJsDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showScriptImporter = true
                    } label: {
                        Label(s.importLocalJs, systemImage: "doc.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.theme.accent)

                    Button {
                        showUrlImportSheet = true
                    } label: {
                        Label(s.importFromUrl, systemImage: "link")
                    }
                    .buttonStyle(.bordered)
                }
                #endif

                if appState.userApis.isEmpty {
                    Text(s.userApiEmptyHint)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(appState.userApis) { api in
                        HStack(spacing: 12) {
                            Image(systemName: api.enabled ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(api.enabled ? appState.theme.accent : .secondary)
                                .font(.title3)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(api.name).font(.body.weight(.semibold))
                                    Text("v\(api.version)")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.secondary.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                                if !api.description.isEmpty {
                                    Text(api.description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if !api.capabilities.isEmpty {
                                    Text("\(s.userApiSupportedSources): " + api.capabilities.map(\.source).joined(separator: ", ").uppercased())
                                        .font(.caption2)
                                        .foregroundStyle(appState.theme.accent)
                                }
                            }

                            Spacer()

                            if !api.enabled {
                                Button(s.enableBtn) {
                                    Task { await appState.activateUserApi(api.id) }
                                }
                                .buttonStyle(.bordered)
                            }

                            Button(role: .destructive) {
                                Task { await appState.deleteUserApi(api.id) }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .pointingHandCursor()
                            .help(s.deleteUserApi)
                        }
                        .padding(.vertical, 4)
                    }
                }
            } header: {
                Text(s.userApiHeader)
            }

            // 2. Playback & Quality
            Section(s.playbackSection) {
                Picker(s.preferredQuality, selection: $state.settings.preferred_quality) {
                    ForEach(Quality.allCases) { q in
                        Text(q.displayName).tag(q)
                    }
                }
                .onChange(of: state.settings.preferred_quality) { _, _ in appState.saveSettings() }

                Toggle(s.autoSwitchSource, isOn: $state.settings.auto_switch_source)
                    .onChange(of: state.settings.auto_switch_source) { _, _ in appState.saveSettings() }

                Toggle(s.showTranslation, isOn: $state.settings.show_translation)
                    .onChange(of: state.settings.show_translation) { _, _ in appState.saveSettings() }

                Toggle(s.showRomaji, isOn: $state.settings.show_romaji)
                    .onChange(of: state.settings.show_romaji) { _, _ in appState.saveSettings() }

                HStack {
                    Label(s.sleepTimer, systemImage: "moon.zzz")
                    Spacer()
                    Text(appState.player.sleepTimerBadgeText ?? s.sleepTimerOff)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(appState.player.isSleepTimerActive ? appState.theme.accent : .secondary)
                    Button(appState.player.isSleepTimerActive ? s.cancel : s.apply) {
                        if appState.player.isSleepTimerActive {
                            appState.player.cancelSleepTimer()
                            appState.showToast(s.sleepTimerCancelledToast)
                        } else {
                            appState.showSleepTimerSheet = true
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .pointingHandCursor()
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    appState.showSleepTimerSheet = true
                }
            }

            #if os(macOS)
            // 2.5 Desktop Lyric Customization
            Section(s.desktopLyricSection) {
                Toggle(s.alwaysOnTop, isOn: Binding<Bool>(
                    get: { (state.settings.extra["lyric.alwaysOnTop"] ?? "true") == "true" },
                    set: {
                        state.settings.extra["lyric.alwaysOnTop"] = $0 ? "true" : "false"
                        appState.saveSettings()
                        DesktopLyricPanelController.shared.applyWindowSettings(appState: appState)
                    }
                ))

                Toggle(s.lockLyric, isOn: $state.settings.desktop_lyric_locked)
                    .onChange(of: state.settings.desktop_lyric_locked) { _, _ in
                        appState.saveSettings()
                        DesktopLyricPanelController.shared.applyWindowSettings(appState: appState)
                    }

                HStack {
                    Text("\(s.fontSize) (\(Int(state.settings.desktop_lyric_font_size)) pt)")
                    Spacer()
                    StyledSlider(
                        value: Binding<Double>(
                            get: { Double(state.settings.desktop_lyric_font_size) },
                            set: {
                                state.settings.desktop_lyric_font_size = Float($0.rounded())
                                appState.saveSettings()
                            }
                        ),
                        in: 14...56,
                        tint: appState.theme.accent
                    )
                    .frame(width: 210)
                }

                Picker(s.fontStyle, selection: Binding<DesktopLyricFontOption>(
                    get: { DesktopLyricFontOption(rawValue: state.settings.extra["lyric.font"] ?? "") ?? .rounded },
                    set: {
                        state.settings.extra["lyric.font"] = $0.rawValue
                        appState.saveSettings()
                    }
                )) {
                    ForEach(DesktopLyricFontOption.allCases) { opt in
                        Text(opt.displayName).tag(opt)
                    }
                }

                ColorPicker(s.lyricColor, selection: Binding<Color>(
                    get: {
                        if let hex = state.settings.extra["lyric.color"], !hex.isEmpty {
                            return Color(hexString: hex, fallback: appState.theme.accent)
                        }
                        return appState.theme.accent
                    },
                    set: {
                        state.settings.extra["lyric.color"] = $0.toHexString()
                        appState.saveSettings()
                    }
                ), supportsOpacity: false)

                ColorPicker(s.transColor, selection: Binding<Color>(
                    get: {
                        if let hex = state.settings.extra["lyric.transColor"], !hex.isEmpty {
                            return Color(hexString: hex, fallback: .white)
                        }
                        return .white
                    },
                    set: {
                        state.settings.extra["lyric.transColor"] = $0.toHexString()
                        appState.saveSettings()
                    }
                ), supportsOpacity: false)

                HStack {
                    let bgVal = Double(state.settings.extra["lyric.bgOpacity"] ?? "") ?? 0.22
                    Text("\(s.bgOpacity) (\(Int(bgVal * 100))%)")
                    Spacer()
                    StyledSlider(
                        value: Binding<Double>(
                            get: { Double(state.settings.extra["lyric.bgOpacity"] ?? "") ?? 0.22 },
                            set: {
                                state.settings.extra["lyric.bgOpacity"] = String(format: "%.2f", $0)
                                appState.saveSettings()
                            }
                        ),
                        in: 0...0.85,
                        tint: appState.theme.accent
                    )
                    .frame(width: 210)
                }

                HStack {
                    let textVal = Double(state.settings.extra["lyric.textOpacity"] ?? "") ?? 1.0
                    Text("\(s.textOpacity) (\(Int(textVal * 100))%)")
                    Spacer()
                    StyledSlider(
                        value: Binding<Double>(
                            get: { Double(state.settings.extra["lyric.textOpacity"] ?? "") ?? 1.0 },
                            set: {
                                state.settings.extra["lyric.textOpacity"] = String(format: "%.2f", $0)
                                appState.saveSettings()
                            }
                        ),
                        in: 0.25...1.0,
                        tint: appState.theme.accent
                    )
                    .frame(width: 210)
                }

                HStack {
                    Spacer()
                    Button {
                        DesktopLyricPanelController.shared.toggle(appState: appState)
                    } label: {
                        Label(appState.isDesktopLyricOpen ? s.closeDesktopLyric : s.openDesktopLyric, systemImage: "text.bubble")
                    }
                    .buttonStyle(.bordered)
                }
            }
            #endif

            // 3. Appearance & Theme
            Section(s.appearanceSection) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(s.themeColor)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(AppTheme.allThemes) { th in
                                    Button {
                                        state.settings.theme_id = th.id
                                        appState.saveSettings()
                                    } label: {
                                        VStack(spacing: 6) {
                                            Circle()
                                                .fill(th.accent)
                                                .frame(width: 28, height: 28)
                                                .overlay {
                                                    if state.settings.theme_id == th.id {
                                                        Image(systemName: "checkmark")
                                                            .font(.caption.bold())
                                                            .foregroundStyle(.white)
                                                    }
                                                }
                                            Text(th.name)
                                                .font(.caption2)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 68)
                                    }
                                    .buttonStyle(.plain)
                                    .pointingHandCursor()
                                }
                            }
                        }
                    }

                    #if os(macOS)
                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text(s.appIconRealtimeDesc)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 14) {
                            let currentIconId = state.settings.extra["app.icon"] ?? "emerald"
                            ForEach(AppIconOption.allIcons) { iconOpt in
                                let selected = currentIconId == iconOpt.id
                                Button {
                                    state.settings.extra["app.icon"] = iconOpt.id
                                    appState.saveSettings()
                                    AppIconOption.applyDockIcon(id: iconOpt.id)
                                    appState.showToast("已切换应用图标为「\(iconOpt.name)」")
                                } label: {
                                    VStack(spacing: 6) {
                                        Group {
                                            if let nsImg = iconOpt.loadNSImage() {
                                                Image(nsImage: nsImg)
                                                    .resizable()
                                                    .scaledToFit()
                                            } else {
                                                RoundedRectangle(cornerRadius: 12)
                                                    .fill(Color.secondary.opacity(0.2))
                                            }
                                        }
                                        .frame(width: 58, height: 58)
                                        .padding(3)
                                        .background(
                                            RoundedRectangle(cornerRadius: 14)
                                                .stroke(selected ? appState.theme.accent : Color.clear, lineWidth: 2)
                                        )

                                        Text(iconOpt.name)
                                            .font(.caption2.weight(selected ? .semibold : .regular))
                                            .foregroundStyle(selected ? appState.theme.accent : .primary)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 72)
                                }
                                .buttonStyle(.plain)
                                .pointingHandCursor()
                            }
                        }
                    }
                    #endif
                }
                .padding(.vertical, 6)
            }

            // 4. Download Settings
            Section(s.downloadSection) {
                #if os(iOS)
                VStack(alignment: .leading, spacing: 6) {
                    Text(s.downloadDir)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        TextField("", text: $downloadDirText, prompt: Text(s.downloadDirPlaceholder))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                        Button(s.apply) {
                            state.settings.download_dir = downloadDirText.trimmingCharacters(in: .whitespacesAndNewlines)
                            appState.saveSettings()
                            appState.showToast("下载目录已更新")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(s.fileNameTemplate)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("", text: $state.settings.file_name_template, prompt: Text("{singer} - {name}"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { appState.saveSettings() }
                }
                #else
                HStack(spacing: 10) {
                    Text(s.downloadDir)
                        .frame(width: 84, alignment: .leading)
                        .foregroundStyle(.secondary)
                    TextField("", text: $downloadDirText, prompt: Text(s.downloadDirPlaceholder))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                    Button(s.apply) {
                        state.settings.download_dir = downloadDirText.trimmingCharacters(in: .whitespacesAndNewlines)
                        appState.saveSettings()
                        appState.showToast("下载目录已更新")
                    }
                    .buttonStyle(.bordered)
                    .pointingHandCursor()
                }

                HStack(spacing: 10) {
                    Text(s.fileNameTemplate)
                        .frame(width: 84, alignment: .leading)
                        .foregroundStyle(.secondary)
                    TextField("", text: $state.settings.file_name_template, prompt: Text("{singer} - {name}"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { appState.saveSettings() }
                }
                #endif

                Toggle(s.writeMetadataTags, isOn: $state.settings.write_metadata_tags)
                    .onChange(of: state.settings.write_metadata_tags) { _, _ in appState.saveSettings() }

                Toggle(s.embedLyric, isOn: $state.settings.embed_lyric_in_file)
                    .onChange(of: state.settings.embed_lyric_in_file) { _, _ in appState.saveSettings() }
            }

            // 5. Network Proxy
            Section(s.proxySection) {
                let hasProxy = !(state.settings.proxy_url ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                HStack(spacing: 8) {
                    Text(s.currentMode)
                        .foregroundStyle(.secondary)
                    Text(hasProxy ? s.proxyEnabled : s.directMode)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((hasProxy ? Color.orange : appState.theme.accent).opacity(0.16))
                        .foregroundStyle(hasProxy ? .orange : appState.theme.accent)
                        .clipShape(Capsule())
                    Spacer()
                }

                #if os(iOS)
                VStack(alignment: .leading, spacing: 8) {
                    Text(s.proxyAddress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("", text: $proxyText, prompt: Text(s.proxyPlaceholder))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                    HStack(spacing: 8) {
                        Button(s.save) {
                            let trimmed = proxyText.trimmingCharacters(in: .whitespacesAndNewlines)
                            state.settings.proxy_url = trimmed.isEmpty ? nil : trimmed
                            appState.saveSettings()
                            appState.showToast(trimmed.isEmpty ? s.directMode : s.proxyEnabled)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(appState.theme.accent)

                        if hasProxy {
                            Button(s.clearProxy) {
                                proxyText = ""
                                state.settings.proxy_url = nil
                                appState.saveSettings()
                                appState.showToast(s.directMode)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
                #else
                HStack(spacing: 10) {
                    Text(s.proxyAddress)
                        .frame(width: 84, alignment: .leading)
                        .foregroundStyle(.secondary)
                    TextField(
                        "",
                        text: $proxyText,
                        prompt: Text(s.proxyPlaceholder)
                    )
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)

                    Button(s.save) {
                        let trimmed = proxyText.trimmingCharacters(in: .whitespacesAndNewlines)
                        state.settings.proxy_url = trimmed.isEmpty ? nil : trimmed
                        appState.saveSettings()
                        appState.showToast(trimmed.isEmpty ? s.directMode : s.proxyEnabled)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.theme.accent)
                    .pointingHandCursor()

                    if hasProxy {
                        Button(s.clearProxy) {
                            proxyText = ""
                            state.settings.proxy_url = nil
                            appState.saveSettings()
                            appState.showToast(s.directMode)
                        }
                        .buttonStyle(.bordered)
                        .pointingHandCursor()
                    }
                }
                #endif
            }

            // 5.5 Multi-Device LAN Sync
            Section(s.syncSection) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(s.syncServerSub)
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    #if os(iOS)
                    HStack(spacing: 8) {
                        TextField("", text: $syncServerPortText, prompt: Text("9527"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.numberPad)
                            .frame(width: 82)
                        TextField("", text: $syncServerAuthText, prompt: Text(s.authCode))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                    }
                    if appState.syncServerAddress != nil {
                        Button(s.stopSyncServer, role: .destructive) {
                            appState.stopSyncServer()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        Button(s.startSyncServer) {
                            let port = UInt16(syncServerPortText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 9527
                            let code = syncServerAuthText.trimmingCharacters(in: .whitespacesAndNewlines)
                            Task { await appState.startSyncServer(port: port, authCode: code) }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(appState.theme.accent)
                    }
                    #else
                    HStack(spacing: 10) {
                        Text(s.listenPort)
                            .frame(width: 84, alignment: .leading)
                            .foregroundStyle(.secondary)
                        TextField("", text: $syncServerPortText, prompt: Text("9527"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)

                        Text(s.authCode)
                            .foregroundStyle(.secondary)
                        TextField("", text: $syncServerAuthText, prompt: Text(s.authCode))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 120)

                        Spacer()

                        if appState.syncServerAddress != nil {
                            Button(s.stopSyncServer, role: .destructive) {
                                appState.stopSyncServer()
                            }
                            .buttonStyle(.bordered)
                            .pointingHandCursor()
                        } else {
                            Button(s.startSyncServer) {
                                let port = UInt16(syncServerPortText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 9527
                                let code = syncServerAuthText.trimmingCharacters(in: .whitespacesAndNewlines)
                                Task { await appState.startSyncServer(port: port, authCode: code) }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(appState.theme.accent)
                            .pointingHandCursor()
                        }
                    }
                    #endif

                    if let addr = appState.syncServerAddress {
                        HStack(spacing: 10) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundStyle(appState.theme.accent)
                            Text("\(addr)  ·  \(s.authCode): \(syncServerAuthText.isEmpty ? "-" : syncServerAuthText)")
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                                .lineLimit(2)
                            Spacer()
                            Button(s.copyAddress) {
                                #if os(macOS)
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(addr, forType: .string)
                                #elseif os(iOS)
                                UIPasteboard.general.string = addr
                                #endif
                                appState.showToast(s.copyAddress)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .pointingHandCursor()
                        }
                        .padding(10)
                        .background(appState.theme.accent.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text(s.syncClientSub)
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    #if os(iOS)
                    TextField("", text: $syncUrlText, prompt: Text("ws://192.168.1.5:9527"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                    HStack(spacing: 8) {
                        TextField("", text: $syncCodeText, prompt: Text(s.authCode))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                        Button(s.syncNow) {
                            state.settings.sync_server_url = syncUrlText.trimmingCharacters(in: .whitespacesAndNewlines)
                            state.settings.sync_auth_code = syncCodeText.trimmingCharacters(in: .whitespacesAndNewlines)
                            appState.saveSettings()
                            Task { await appState.runSync(mode: "merge") }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(appState.theme.accent)
                    }
                    #else
                    HStack(spacing: 10) {
                        Text(s.serverAddress)
                            .frame(width: 84, alignment: .leading)
                            .foregroundStyle(.secondary)
                        TextField("", text: $syncUrlText, prompt: Text("ws://192.168.1.5:9527"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)

                        TextField("", text: $syncCodeText, prompt: Text(s.authCode))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 110)

                        Button(s.syncNow) {
                            state.settings.sync_server_url = syncUrlText.trimmingCharacters(in: .whitespacesAndNewlines)
                            state.settings.sync_auth_code = syncCodeText.trimmingCharacters(in: .whitespacesAndNewlines)
                            appState.saveSettings()
                            Task { await appState.runSync(mode: "merge") }
                        }
                        .buttonStyle(.bordered)
                        .pointingHandCursor()
                    }
                    #endif
                }
            }

            // 6. Full Backup & Multi-Cloud Restore
            CloudBackupSectionView()

            // 7. Dislike Blacklist
            Section("\(s.dislikeSection) (\(appState.dislikeRules.count))") {
                if appState.dislikeRules.isEmpty {
                    Text(s.noDislikes).font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(appState.dislikeRules) { rule in
                        HStack {
                            Text([rule.name, rule.singer].compactMap { $0 }.joined(separator: " - "))
                            Spacer()
                            Button(s.remove) {
                                appState.deleteDislike(rule.id)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                        }
                    }
                }
            }

            // 7. Data & Cache
            Section(s.cacheSection) {
                HStack {
                    Button(s.clearCache) {
                        appState.clearCaches()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(s.navSettings)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            proxyText = appState.settings.proxy_url ?? ""
            syncUrlText = appState.settings.sync_server_url ?? ""
            syncCodeText = appState.settings.sync_auth_code ?? ""
            downloadDirText = appState.settings.download_dir
            appState.reloadUserApis()
            appState.reloadDislikes()
        }
        .fileImporter(
            isPresented: $showScriptImporter,
            allowedContentTypes: [.javaScript, .plainText, .sourceCode],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let content = try? String(contentsOf: url, encoding: .utf8) {
                    Task { await appState.importUserApiScript(content) }
                }
            }
        }
        .fileImporter(
            isPresented: $showLegacyDirImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let accessed = url.startAccessingSecurityScopedResource()
                Task {
                    await appState.importLegacyLxData(customDir: url.path)
                    if accessed { url.stopAccessingSecurityScopedResource() }
                }
            }
        }
        .sheet(isPresented: $showUrlImportSheet) {
            VStack(spacing: 16) {
                Text(s.userApiUrlImportTitle)
                    .font(.headline)
                TextField("", text: $importUrlText, prompt: Text(s.userApiUrlPlaceholder))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button(s.cancel) { showUrlImportSheet = false }
                    Spacer()
                    Button(s.importBtn) {
                        let url = importUrlText.trimmingCharacters(in: .whitespacesAndNewlines)
                        showUrlImportSheet = false
                        importUrlText = ""
                        if !url.isEmpty {
                            Task { await appState.importUserApiUrl(url) }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.theme.accent)
                }
            }
            .padding()
            #if os(macOS)
            .frame(width: 420)
            #else
            .presentationDetents([.height(220)])
            #endif
        }
    }
}
