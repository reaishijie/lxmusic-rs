import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

public enum BackupProviderTab: String, CaseIterable, Identifiable {
    case local = "本地文件"
    case icloud = "iCloud"
    case webdav = "WebDAV"
    case s3 = "S3 存储"
    case googleDrive = "Google Drive"
    case oneDrive = "OneDrive"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .local: return "folder"
        case .icloud: return "icloud"
        case .webdav: return "server.rack"
        case .s3: return "externaldrive.connected.to.line.below"
        case .googleDrive: return "globe"
        case .oneDrive: return "cloud"
        }
    }

    public func displayName(_ s: AppStrings) -> String {
        switch self {
        case .local: return s.backupLocalTab
        case .icloud: return "iCloud"
        case .webdav: return "WebDAV"
        case .s3: return s.backupS3Tab
        case .googleDrive: return "Google Drive"
        case .oneDrive: return "OneDrive"
        }
    }

    public func localizedSubtitle(_ s: AppStrings) -> String {
        switch self {
        case .local: return s.backupLocalSubtitle
        case .icloud: return s.backupICloudSubtitle
        case .webdav: return s.backupWebDAVSubtitle
        case .s3: return s.backupS3Subtitle
        case .googleDrive: return s.backupGDriveSubtitle
        case .oneDrive: return s.backupOneDriveSubtitle
        }
    }
}

public struct CloudBackupSectionView: View {
    @Environment(AppState.self) private var appState
    @State private var provider: BackupProviderTab = .local
    @State private var showLocalImportPicker = false

    // WebDAV
    @State private var webdavUrl = ""
    @State private var webdavUser = ""
    @State private var webdavPass = ""

    // S3
    @State private var s3Endpoint = ""
    @State private var s3Region = ""
    @State private var s3Bucket = ""
    @State private var s3Key = ""
    @State private var s3AccessKey = ""
    @State private var s3SecretKey = ""
    @State private var s3PathStyle = true

    // iCloud / Google Drive / OneDrive
    @State private var icloudFileName = ""
    @State private var gdriveToken = ""
    @State private var gdriveFileName = ""
    @State private var onedriveToken = ""
    @State private var onedriveFileName = ""

    public var body: some View {
        let s = appState.strings
        Section {
            VStack(alignment: .leading, spacing: 14) {
                // Header summary
                HStack(spacing: 6) {
                    Image(systemName: "externaldrive.badge.checkmark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .foregroundStyle(appState.theme.accent)
                    Text(s.backupSummaryDesc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Provider Selector Bar (responsive pill cards)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 108, maximum: 150), spacing: 8)],
                    spacing: 8
                ) {
                    ForEach(BackupProviderTab.allCases) { tab in
                        let selected = provider == tab
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                provider = tab
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: tab.iconName)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 13, height: 13)
                                    .frame(width: 16, height: 16)
                                Text(tab.displayName(s))
                                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .padding(.horizontal, 8)
                            .background(selected ? appState.theme.accent.opacity(0.16) : Color.secondary.opacity(0.08))
                            .foregroundStyle(selected ? appState.theme.accent : .primary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(selected ? appState.theme.accent.opacity(0.65) : Color.secondary.opacity(0.18), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .pointingHandCursor()
                    }
                }

                // Active Provider Form Card
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(provider.displayName(s))
                            .font(.subheadline.weight(.semibold))
                        Text(provider.localizedSubtitle(s))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    providerFields

                    Divider()

                    // Action Footer
                    HStack(spacing: 10) {
                        if provider != .local {
                            Button(s.backupSaveConfig) {
                                persistConfig()
                                appState.showToast("\(s.save) \(provider.displayName(s))")
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if appState.isBackupBusy {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(s.backupSyncing)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Button {
                                persistConfig()
                                triggerRestore()
                            } label: {
                                Label(s.backupRestoreBtn, systemImage: "arrow.down.doc")
                            }
                            .buttonStyle(.bordered)

                            Button {
                                persistConfig()
                                triggerBackup()
                            } label: {
                                Label(s.backupNowBtn, systemImage: "arrow.up.doc")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(appState.theme.accent)
                        }
                    }
                }
                .padding(14)
                .background(Color.secondary.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.secondary.opacity(0.16), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(.vertical, 6)
        } header: {
            Text(s.backupSectionTitle)
        }
        .onAppear { loadSavedConfig() }
        .fileImporter(
            isPresented: $showLocalImportPicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let accessed = url.startAccessingSecurityScopedResource()
                Task {
                    await appState.restoreFromTarget([
                        "provider": "local",
                        "file_path": url.path,
                    ])
                    if accessed { url.stopAccessingSecurityScopedResource() }
                }
            }
        }
    }

    @ViewBuilder
    private var providerFields: some View {
        let s = appState.strings
        switch provider {
        case .local:
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                    .foregroundStyle(appState.theme.accent)
                Text(s.backupLocalHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)

        case .icloud:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: appState.isICloudAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .foregroundStyle(appState.isICloudAvailable ? appState.theme.accent : .orange)
                    Text(appState.isICloudAvailable
                         ? s.backupICloudConnected
                         : s.backupICloudMissing)
                        .font(.caption)
                        .foregroundStyle(appState.isICloudAvailable ? Color.secondary : Color.orange)
                }
                BackupFieldRow(label: s.backupFileNameLabel) {
                    PlaceholderTextField(placeholder: "lx-music-me-backup.json", text: $icloudFileName)
                }
            }

        case .webdav:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: s.backupServerUrlLabel) {
                    PlaceholderTextField(placeholder: "https://dav.jianguoyun.com/dav/LXMusicMe/backup.json", text: $webdavUrl)
                }
                BackupFieldRow(label: s.backupUsernameLabel) {
                    PlaceholderTextField(placeholder: s.backupUsernamePlaceholder, text: $webdavUser)
                }
                BackupFieldRow(label: s.backupPasswordLabel) {
                    RevealableSecretField(placeholder: s.backupPasswordPlaceholder, text: $webdavPass)
                }
            }

        case .s3:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: "Endpoint") {
                    PlaceholderTextField(placeholder: "https://<account>.r2.cloudflarestorage.com", text: $s3Endpoint)
                }
                BackupFieldRow(label: "Region") {
                    PlaceholderTextField(placeholder: s.backupRegionPlaceholder, text: $s3Region)
                }
                BackupFieldRow(label: "Bucket") {
                    PlaceholderTextField(placeholder: s.backupBucketPlaceholder, text: $s3Bucket)
                }
                BackupFieldRow(label: s.backupObjectKeyLabel) {
                    PlaceholderTextField(placeholder: "lx-music-me/backup.json", text: $s3Key)
                }
                BackupFieldRow(label: "Access Key") {
                    PlaceholderTextField(placeholder: "Access Key ID", text: $s3AccessKey)
                }
                BackupFieldRow(label: "Secret Key") {
                    RevealableSecretField(placeholder: "Secret Access Key", text: $s3SecretKey)
                }
                BackupFieldRow(label: s.backupPathStyleLabel) {
                    Toggle(s.backupPathStyleToggle, isOn: $s3PathStyle)
                        .font(.caption)
                }
            }

        case .googleDrive:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: "Access Token") {
                    RevealableSecretField(placeholder: "Google OAuth2 Bearer Token", text: $gdriveToken)
                }
                BackupFieldRow(label: s.backupFileNameLabel) {
                    PlaceholderTextField(placeholder: "lx-music-me-backup.json", text: $gdriveFileName)
                }
            }

        case .oneDrive:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: "Access Token") {
                    RevealableSecretField(placeholder: "Microsoft Graph OAuth2 Bearer Token", text: $onedriveToken)
                }
                BackupFieldRow(label: s.backupFileNameLabel) {
                    PlaceholderTextField(placeholder: "lx-music-me-backup.json", text: $onedriveFileName)
                }
            }
        }
    }

    private func triggerBackup() {
        switch provider {
        case .local:
            #if os(macOS)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "lx-music-me-backup.json"
            if panel.runModal() == .OK, let url = panel.url {
                Task {
                    await appState.backupToTarget([
                        "provider": "local",
                        "file_path": url.path,
                    ])
                }
            }
            #else
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let path = docs.appendingPathComponent("lx-music-me-backup.json").path
            Task { await appState.backupToTarget(["provider": "local", "file_path": path]) }
            #endif

        case .icloud:
            let fname = icloudFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.backupToTarget([
                    "provider": "i_cloud",
                    "file_name": fname.isEmpty ? "lx-music-me-backup.json" : fname,
                ])
            }

        case .webdav:
            Task {
                await appState.backupToTarget([
                    "provider": "web_dav",
                    "url": webdavUrl.trimmingCharacters(in: .whitespacesAndNewlines),
                    "username": webdavUser,
                    "password": webdavPass,
                ])
            }

        case .s3:
            let region = s3Region.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = s3Key.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.backupToTarget([
                    "provider": "s3",
                    "endpoint": s3Endpoint.trimmingCharacters(in: .whitespacesAndNewlines),
                    "region": region.isEmpty ? "auto" : region,
                    "bucket": s3Bucket.trimmingCharacters(in: .whitespacesAndNewlines),
                    "object_key": key.isEmpty ? "lx-music-me/backup.json" : key,
                    "access_key": s3AccessKey,
                    "secret_key": s3SecretKey,
                    "path_style": s3PathStyle,
                ])
            }

        case .googleDrive:
            let fname = gdriveFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.backupToTarget([
                    "provider": "google_drive",
                    "access_token": gdriveToken.trimmingCharacters(in: .whitespacesAndNewlines),
                    "file_name": fname.isEmpty ? "lx-music-me-backup.json" : fname,
                ])
            }

        case .oneDrive:
            let fname = onedriveFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.backupToTarget([
                    "provider": "one_drive",
                    "access_token": onedriveToken.trimmingCharacters(in: .whitespacesAndNewlines),
                    "file_name": fname.isEmpty ? "lx-music-me-backup.json" : fname,
                ])
            }
        }
    }

    private func triggerRestore() {
        switch provider {
        case .local:
            showLocalImportPicker = true

        case .icloud:
            let fname = icloudFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.restoreFromTarget([
                    "provider": "i_cloud",
                    "file_name": fname.isEmpty ? "lx-music-me-backup.json" : fname,
                ])
            }

        case .webdav:
            Task {
                await appState.restoreFromTarget([
                    "provider": "web_dav",
                    "url": webdavUrl.trimmingCharacters(in: .whitespacesAndNewlines),
                    "username": webdavUser,
                    "password": webdavPass,
                ])
            }

        case .s3:
            let region = s3Region.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = s3Key.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.restoreFromTarget([
                    "provider": "s3",
                    "endpoint": s3Endpoint.trimmingCharacters(in: .whitespacesAndNewlines),
                    "region": region.isEmpty ? "auto" : region,
                    "bucket": s3Bucket.trimmingCharacters(in: .whitespacesAndNewlines),
                    "object_key": key.isEmpty ? "lx-music-me/backup.json" : key,
                    "access_key": s3AccessKey,
                    "secret_key": s3SecretKey,
                    "path_style": s3PathStyle,
                ])
            }

        case .googleDrive:
            let fname = gdriveFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.restoreFromTarget([
                    "provider": "google_drive",
                    "access_token": gdriveToken.trimmingCharacters(in: .whitespacesAndNewlines),
                    "file_name": fname.isEmpty ? "lx-music-me-backup.json" : fname,
                ])
            }

        case .oneDrive:
            let fname = onedriveFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task {
                await appState.restoreFromTarget([
                    "provider": "one_drive",
                    "access_token": onedriveToken.trimmingCharacters(in: .whitespacesAndNewlines),
                    "file_name": fname.isEmpty ? "lx-music-me-backup.json" : fname,
                ])
            }
        }
    }

    private func loadSavedConfig() {
        let extra = appState.settings.extra
        webdavUrl = extra["backup.webdav.url"] ?? ""
        webdavUser = extra["backup.webdav.user"] ?? ""
        webdavPass = extra["backup.webdav.pass"] ?? ""
        s3Endpoint = extra["backup.s3.endpoint"] ?? ""
        s3Region = extra["backup.s3.region"] ?? ""
        s3Bucket = extra["backup.s3.bucket"] ?? ""
        s3Key = extra["backup.s3.key"] ?? ""
        s3AccessKey = extra["backup.s3.ak"] ?? ""
        s3SecretKey = extra["backup.s3.sk"] ?? ""
        s3PathStyle = (extra["backup.s3.path_style"] ?? "true") == "true"
        icloudFileName = extra["backup.icloud.file"] ?? ""
        gdriveToken = extra["backup.gdrive.token"] ?? ""
        gdriveFileName = extra["backup.gdrive.file"] ?? ""
        onedriveToken = extra["backup.onedrive.token"] ?? ""
        onedriveFileName = extra["backup.onedrive.file"] ?? ""
    }

    private func persistConfig() {
        appState.settings.extra["backup.webdav.url"] = webdavUrl
        appState.settings.extra["backup.webdav.user"] = webdavUser
        appState.settings.extra["backup.webdav.pass"] = webdavPass
        appState.settings.extra["backup.s3.endpoint"] = s3Endpoint
        appState.settings.extra["backup.s3.region"] = s3Region
        appState.settings.extra["backup.s3.bucket"] = s3Bucket
        appState.settings.extra["backup.s3.key"] = s3Key
        appState.settings.extra["backup.s3.ak"] = s3AccessKey
        appState.settings.extra["backup.s3.sk"] = s3SecretKey
        appState.settings.extra["backup.s3.path_style"] = s3PathStyle ? "true" : "false"
        appState.settings.extra["backup.icloud.file"] = icloudFileName
        appState.settings.extra["backup.gdrive.token"] = gdriveToken
        appState.settings.extra["backup.gdrive.file"] = gdriveFileName
        appState.settings.extra["backup.onedrive.token"] = onedriveToken
        appState.settings.extra["backup.onedrive.file"] = onedriveFileName
        appState.saveSettings()
    }
}

private struct BackupFieldRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(iOS)
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        #else
        HStack(alignment: .center, spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .trailing)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        #endif
    }
}

private struct PlaceholderTextField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder))
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
    }
}

private struct RevealableSecretField: View {
    @Environment(AppState.self) private var appState
    let placeholder: String
    @Binding var text: String
    @State private var isRevealed = false

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if isRevealed {
                    TextField("", text: $text, prompt: Text(placeholder))
                } else {
                    SecureField("", text: $text, prompt: Text(placeholder))
                }
            }
            .labelsHidden()
            .textFieldStyle(.roundedBorder)

            Button {
                isRevealed.toggle()
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .help(isRevealed ? appState.strings.hideSecret : appState.strings.showSecret)
        }
    }
}
