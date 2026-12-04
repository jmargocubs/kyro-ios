#if os(iOS) && (KYRO_ROOMS_EXPERIMENTAL || KYRO_PERSONAL_BUILD)
import SwiftUI
import UniformTypeIdentifiers

extension KyroMigrationStore {
    @MainActor static func live() -> KyroMigrationStore {
        let secrets = KeychainLiveTVSecretStore()
        return KyroMigrationStore(
            defaults: .standard, support: URL.applicationSupportDirectory,
            readSecret: { account in MainActor.assumeIsolated { secrets.read(account: account) } },
            saveSecret: { account, value in MainActor.assumeIsolated { secrets.save(value, account: account) } })
    }

    /// Call at launch before any store is created.
    @MainActor static func applyPendingImport() {
        KyroMigrationStaging(store: live()).applyPending()
    }
}

struct KyroMigrationView: View {
    let model: SettingsBackupModel
    @State private var password = ""
    @State private var confirmation = ""
    @State private var document: SettingsBackupFileDocument?
    @State private var showsExporter = false
    @State private var showsImporter = false
    @State private var chosen: Data?
    @State private var payload: KyroMigrationPayload?
    @State private var preferBackupProgress = false
    @State private var message = UserDefaults.standard.string(forKey: KyroMigrationStaging.resultKey)
    @State private var isBusy = false

    var body: some View {
        List {
            if let message {
                Section { Text(message) }.listRowBackground(Color.siloGroupedCell)
            }
            Section {
                SecureField("Password", text: $password)
                SecureField("Confirm password", text: $confirmation)
                Button("Create Encrypted Backup") { Task { await export() } }
                    .disabled(isBusy || password.count < KyroMigrationCrypto.minimumPassword || password != confirmation)
            } header: {
                Text("Export")
            } footer: {
                Text("Includes Live TV providers and their sign-ins, Radio source addresses, favorites, history and statistics, and podcasts including private feeds. At least 10 characters. A lost password can't be recovered.")
            }
            .listRowBackground(Color.siloGroupedCell)
            Section {
                Button("Choose Migration Backup") { showsImporter = true }.disabled(isBusy)
                if chosen != nil && payload == nil {
                    Button("Unlock With Password Above") { Task { await unlock() } }
                        .disabled(isBusy || password.isEmpty)
                }
                if let payload {
                    let summary = KyroMigrationStore.summary(payload)
                    LabeledContent("Live TV providers", value: "\(summary.providers)")
                    LabeledContent("Radio sources", value: "\(summary.radioSources)")
                    LabeledContent("Radio favorites", value: "\(summary.radioFavorites)")
                    LabeledContent("Podcasts", value: "\(summary.podcasts)")
                    LabeledContent("Episodes with progress", value: "\(summary.progress)")
                    Toggle("Replace newer podcast progress", isOn: $preferBackupProgress)
                    Button("Import") { stage(payload) }
                }
            } header: {
                Text("Import")
            } footer: {
                Text("Import adds to what's here and deletes nothing. It is applied the next time Kyro opens, and has no Undo. Newer podcast progress is kept unless you choose otherwise.")
            }
            .listRowBackground(Color.siloGroupedCell)
        }
        .settingsListChrome()
        .navigationTitle("Complete Migration")
        .siloNavigationTitleDisplayMode(.inline)
        .siloToolbarColorSchemeDark()
        .fileExporter(isPresented: $showsExporter, document: document, contentType: .data,
                      defaultFilename: "Kyro Migration.kyromigration") { result in
            if case .success = result { message = "Encrypted backup saved." }
            document = nil
        }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.data]) { result in
            payload = nil
            chosen = nil
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard size <= KyroMigrationCrypto.maximumBytes, let data = try? Data(contentsOf: url) else {
                message = "Kyro couldn't read that file."
                return
            }
            chosen = data
            message = "Enter the backup's password above, then unlock."
        }
    }

    private func export() async {
        isBusy = true
        defer { isBusy = false }
        // Without a server connection the settings part holds local settings only.
        var settings = await model.exportUnifiedDocument()
        if settings == nil { settings = model.exportDocument() }
        do {
            let payload = try KyroMigrationStore.live().export(settings: settings)
            let secret = password
            let data = try await Task.detached { try KyroMigrationCrypto.seal(payload, password: secret) }.value
            document = SettingsBackupFileDocument(data: data)
            password = ""
            confirmation = ""
            showsExporter = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func unlock() async {
        guard let chosen else { return }
        isBusy = true
        defer { isBusy = false }
        let secret = password
        do {
            payload = try await Task.detached { try KyroMigrationCrypto.open(chosen, password: secret) }.value
            password = ""
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func stage(_ payload: KyroMigrationPayload) {
        do {
            try KyroMigrationStaging(store: .live()).stage(payload, preferBackupProgress: preferBackupProgress)
            self.payload = nil
            chosen = nil
            message = payload.settings == nil
                ? "Ready. Close Kyro from the app switcher and open it again to finish."
                : "Ready. Go back to review and restore app settings, then close Kyro from the app switcher and open it again."
            if let settings = payload.settings { Task { await model.loadUnifiedImport(data: settings) } }
        } catch {
            message = error.localizedDescription
        }
    }
}
#endif
