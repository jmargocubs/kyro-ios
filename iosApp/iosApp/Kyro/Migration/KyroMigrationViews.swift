#if os(iOS) && (KYRO_ROOMS_EXPERIMENTAL || KYRO_PERSONAL_BUILD)
import SwiftUI
import UniformTypeIdentifiers

private struct KyroMigrationDocument: FileDocument {
    static let readableContentTypes = [KyroMigrationFile.documentType]
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw KyroMigrationError.notMigrationFile }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

extension KyroMigrationStore {
    @MainActor static func live() -> KyroMigrationStore {
        let secrets = KeychainLiveTVSecretStore()
        return KyroMigrationStore(
            defaults: .standard, support: URL.applicationSupportDirectory,
            readSecret: { account in MainActor.assumeIsolated { secrets.read(account: account) } },
            saveSecret: { account, value in MainActor.assumeIsolated { secrets.save(value, account: account) } },
            verifiedServerID: { id in MainActor.assumeIsolated { ServerRegistry.shared.entry(with: id)?.verifiedServerId } })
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
    @State private var document: KyroMigrationDocument?
    @State private var showsExporter = false
    @State private var filePicker = SettingsBackupFilePicker()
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
                Text("Includes Live TV providers and their sign-ins, Radio source addresses, favorites, history and statistics, podcasts including private feeds, and each profile's Letterboxd members. At least 10 characters. A lost password can't be recovered.")
            }
            .listRowBackground(Color.siloGroupedCell)
            Section {
                Button("Choose Migration Backup") { presentFilePicker() }.disabled(isBusy)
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
                    LabeledContent("Letterboxd profiles", value: "\(summary.letterboxdProfiles)")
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
        .fileExporter(isPresented: $showsExporter, document: document, contentType: KyroMigrationFile.documentType,
                      defaultFilename: "Kyro Migration.\(KyroMigrationFile.filenameExtension)") { result in
            switch result {
            case .success: message = "Encrypted backup saved."
            case .failure: message = "Kyro couldn't save the encrypted backup."
            }
            document = nil
        }
    }

    private func presentFilePicker() {
        // As-copy import lets Files materialize iCloud Drive items and hand over
        // a local copy; Kyro never requests access to the original in place.
        let shown = filePicker.present(contentTypes: KyroMigrationFile.importerTypes) { url in
            guard let url else { return }
            Task {
                isBusy = true
                defer { isBusy = false }
                payload = nil
                chosen = nil
                do {
                    chosen = try await Task.detached {
                        defer { SettingsBackupFilePicker.discardCopy(url) }
                        return try KyroMigrationFile.readPickerCopy(url)
                    }.value
                    message = "Enter the backup's password above, then unlock."
                } catch let error as KyroMigrationError {
                    message = error.localizedDescription
                } catch {
                    message = "Kyro couldn't read that file. Check that it's available in Files and try again."
                }
            }
        }
        if !shown { message = "Kyro couldn't open Files. Try again." }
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
            document = KyroMigrationDocument(data: data)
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
