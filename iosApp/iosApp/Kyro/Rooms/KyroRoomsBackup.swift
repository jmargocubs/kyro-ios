#if os(iOS) || KYRO_STANDALONE_TESTS
/// The features hidden in Rooms travel with the user's other navigation choices. The layout itself
/// does not: changing it replaces the tab bar, which would close the Restore page midway.
enum KyroRoomsBackup {
    private struct InvalidValue: Error {}

    @MainActor
    static func setting(store: KyroRoomsStore) -> BackupSetting {
        BackupSetting(id: "navigation.hiddenFeatures", group: .navigation, title: "Hidden features",
            validate: { decode($0) != nil },
            read: { encode(store.preferences) },
            write: { value in
                guard let hidden = decode(value) else { throw InvalidValue() }
                for section in KyroRoom.optionalSections {
                    store.preferences.setHidden(section, hidden.contains(section))
                }
            },
            label: { value in
                let hidden = decode(value) ?? []
                return hidden.isEmpty ? "None"
                    : KyroRoom.optionalSections.filter(hidden.contains).map { $0.presentation.title }.joined(separator: ", ")
            })
    }

    static func encode(_ preferences: KyroRoomsPreferences) -> BackupValue {
        .array(KyroRoom.optionalSections.filter(preferences.isHidden).map { .string($0.rawValue) })
    }

    static func decode(_ value: BackupValue) -> Set<KyroGlobalDestination>? {
        guard case .array(let values) = value else { return nil }
        var hidden = Set<KyroGlobalDestination>()
        for value in values {
            guard case .string(let raw) = value, let section = KyroGlobalDestination(rawValue: raw),
                  KyroRoom.optionalSections.contains(section) else { return nil }
            hidden.insert(section)
        }
        return hidden
    }
}
#endif
