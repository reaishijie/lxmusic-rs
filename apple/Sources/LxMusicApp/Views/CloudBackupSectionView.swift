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

    public var subtitle: String {
        switch self {
        case .local: return "导出或导入本地 JSON 备份文件，适合离线归档与手动迁移"
        case .icloud: return "自动读写 iCloud 云盘/LXMusicMe/ 目录，Mac 与 iPhone 无缝同步"
        case .webdav: return "支持坚果云、Nextcloud、Alist、群晖等标准 WebDAV 服务"
        case .s3: return "兼容 AWS S3、Cloudflare R2、MinIO、阿里云 OSS、腾讯云 COS"
        case .googleDrive: return "通过 Google Drive REST API v3 在个人云盘读写备份文件"
        case .oneDrive: return "通过 Microsoft Graph API 在 OneDrive /LXMusicMe/ 目录读写备份"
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
        Section {
            VStack(alignment: .leading, spacing: 14) {
                // Header summary
                HStack(spacing: 6) {
                    Image(systemName: "externaldrive.badge.checkmark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .foregroundStyle(appState.theme.accent)
                    Text("全量备份包含：全部歌单与收藏、自定义音源脚本、所有偏好设置、黑名单及搜索/播放历史")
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
                                Text(tab.rawValue)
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
                        Text(provider.rawValue)
                            .font(.subheadline.weight(.semibold))
                        Text(provider.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    providerFields

                    Divider()

                    // Action Footer
                    HStack(spacing: 10) {
                        if provider != .local {
                            Button("保存配置") {
                                persistConfig()
                                appState.showToast("已保存 \(provider.rawValue) 备份配置")
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if appState.isBackupBusy {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("正在同步备份数据...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Button {
                                persistConfig()
                                triggerRestore()
                            } label: {
                                Label("从备份恢复", systemImage: "arrow.down.doc")
                            }
                            .buttonStyle(.bordered)

                            Button {
                                persistConfig()
                                triggerBackup()
                            } label: {
                                Label("立即备份", systemImage: "arrow.up.doc")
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
            Text("全量配置备份与恢复")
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
        switch provider {
        case .local:
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                    .foregroundStyle(appState.theme.accent)
                Text("点击右下角「立即备份」选择保存位置，或点击「从备份恢复」选择已有的 .json 备份文件。")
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
                         ? "iCloud Drive 已连接（目录：iCloud 云盘/LXMusicMe/）"
                         : "未检测到 iCloud Drive 目录，请在系统设置中开启 iCloud 云盘")
                        .font(.caption)
                        .foregroundStyle(appState.isICloudAvailable ? Color.secondary : Color.orange)
                }
                BackupFieldRow(label: "备份文件名") {
                    PlaceholderTextField(placeholder: "lx-music-me-backup.json", text: $icloudFileName)
                }
            }

        case .webdav:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: "服务地址") {
                    PlaceholderTextField(placeholder: "https://dav.jianguoyun.com/dav/LXMusicMe/backup.json", text: $webdavUrl)
                }
                BackupFieldRow(label: "账号 / 邮箱") {
                    PlaceholderTextField(placeholder: "请输入 WebDAV 用户名", text: $webdavUser)
                }
                BackupFieldRow(label: "应用密码") {
                    RevealableSecretField(placeholder: "请输入 WebDAV 密码或应用专用密码", text: $webdavPass)
                }
            }

        case .s3:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: "Endpoint") {
                    PlaceholderTextField(placeholder: "https://<account>.r2.cloudflarestorage.com", text: $s3Endpoint)
                }
                BackupFieldRow(label: "Region") {
                    PlaceholderTextField(placeholder: "auto 或 us-east-1", text: $s3Region)
                }
                BackupFieldRow(label: "Bucket") {
                    PlaceholderTextField(placeholder: "存储桶名称", text: $s3Bucket)
                }
                BackupFieldRow(label: "对象路径") {
                    PlaceholderTextField(placeholder: "lx-music-me/backup.json", text: $s3Key)
                }
                BackupFieldRow(label: "Access Key") {
                    PlaceholderTextField(placeholder: "Access Key ID", text: $s3AccessKey)
                }
                BackupFieldRow(label: "Secret Key") {
                    RevealableSecretField(placeholder: "Secret Access Key", text: $s3SecretKey)
                }
                BackupFieldRow(label: "路径风格") {
                    Toggle("启用 Path-Style（Cloudflare R2 / MinIO 推荐开启）", isOn: $s3PathStyle)
                        .font(.caption)
                }
            }

        case .googleDrive:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: "Access Token") {
                    RevealableSecretField(placeholder: "Google OAuth2 Bearer Token", text: $gdriveToken)
                }
                BackupFieldRow(label: "备份文件名") {
                    PlaceholderTextField(placeholder: "lx-music-me-backup.json", text: $gdriveFileName)
                }
            }

        case .oneDrive:
            VStack(alignment: .leading, spacing: 10) {
                BackupFieldRow(label: "Access Token") {
                    RevealableSecretField(placeholder: "Microsoft Graph OAuth2 Bearer Token", text: $onedriveToken)
                }
                BackupFieldRow(label: "备份文件名") {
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
            .help(isRevealed ? "隐藏" : "显示")
        }
    }
}
