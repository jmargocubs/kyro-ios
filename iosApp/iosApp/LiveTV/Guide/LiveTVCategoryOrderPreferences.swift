import Foundation

extension LiveTVCategoryPreferences {
    private static let orderCustomizationSuffix = ".orderIsUserCustomized"

    private static func customOrderKey(_ providerID: UUID) -> String {
        "\(key).provider.\(providerID.uuidString)\(orderCustomizationSuffix)"
    }

    /// Removes an older automatic USA-first order from a scoped provider record so the protected
    /// default ordering path sees provider order. Explicit user orders and explicit markers stay.
    static func normalizeLegacyOrder(providerID: UUID, from defaults: UserDefaults = .standard) {
        let storageKey = "\(key).provider.\(providerID.uuidString)"
        guard let data = defaults.data(forKey: storageKey),
              var value = try? JSONDecoder().decode(Self.self, from: data),
              let order = value.order, !order.isEmpty else { return }
        let marker = defaults.object(forKey: customOrderKey(providerID)) as? Bool
        if marker == true { return }
        if marker == false || LiveTVCategoryOrder.isLegacyAutomaticUSAPriority(order, categories: order) {
            value.order = nil
            if let updated = try? JSONEncoder().encode(value) {
                defaults.set(updated, forKey: storageKey)
            }
        }
    }

    /// The unpinned order used by newer category surfaces: provider order unless the provider has
    /// an explicit user order, with old automatic USA-first orders ignored.
    func effectiveUnpinnedOrder(in categories: [String], providerID: UUID?,
                                defaults: UserDefaults = .standard) -> [String] {
        let available = Set(categories).subtracting(hidden).subtracting(pinned)
        let customized: Bool?
        if let providerID {
            if let marker = defaults.object(forKey: Self.customOrderKey(providerID)) as? Bool {
                customized = marker
            } else if let order, !order.isEmpty {
                customized = LiveTVCategoryOrder.isLegacyAutomaticUSAPriority(order, categories: categories)
                    ? false : true
            } else {
                customized = false
            }
        } else {
            customized = order == nil ? false : nil
        }
        return LiveTVCategoryOrder.ordered(categories, order: order, userCustomized: customized)
            .filter { available.contains($0) }
    }

    mutating func moveUnpinnedCustomizingOrder(in categories: [String], from source: IndexSet,
                                               to destination: Int, providerID: UUID?,
                                               defaults: UserDefaults = .standard) {
        var reordered = effectiveUnpinnedOrder(in: categories, providerID: providerID, defaults: defaults)
        reordered.move(fromOffsets: source, toOffset: destination)
        order = reordered
        if let providerID { defaults.set(true, forKey: Self.customOrderKey(providerID)) }
    }

    mutating func useProviderCategoryOrder(providerID: UUID?, defaults: UserDefaults = .standard) {
        order = nil
        if let providerID { defaults.set(false, forKey: Self.customOrderKey(providerID)) }
    }
}
