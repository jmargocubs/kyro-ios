#if os(iOS) || KYRO_STANDALONE_TESTS
import Foundation
import Observation

enum KyroAppAppearance: String, CaseIterable, Identifiable, Sendable {
    case cinema
    case oled
    case studio
    case signature
    case classicDark

    var id: String { rawValue }
    var title: String {
        switch self {
        case .cinema: "Cinema"
        case .studio: "Studio"
        case .signature: "Kyro Signature"
        case .classicDark: "Classic Dark"
        case .oled: "OLED Black"
        }
    }

    /// True when the app chrome should use one pure-black canvas and
    /// near-black cards, without the crimson wash.
    var isOLED: Bool { self == .oled }
}

enum KyroAppFont: String, CaseIterable, Identifiable, Sendable {
    case system, rounded, inter, avenirNext, helveticaNeue, montserrat
    case serif, georgia, playfairDisplay, bodoni
    case dinCondensed, oswald, barlowCondensed, futura
    case mono, menlo, jetBrainsMono
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "SF Pro (System)"
        case .rounded: "SF Pro Rounded"
        case .serif: "New York"
        case .mono: "SF Mono"
        case .avenirNext: "Avenir Next"
        case .helveticaNeue: "Helvetica Neue"
        case .playfairDisplay: "Playfair Display"
        case .bodoni: "Bodoni 72"
        case .dinCondensed: "DIN Condensed"
        case .barlowCondensed: "Barlow Condensed"
        case .jetBrainsMono: "JetBrains Mono"
        default: rawValue.capitalized
        }
    }

    var postScriptName: String? {
        switch self {
        case .system, .rounded, .serif, .mono: nil
        case .inter: "Inter-Regular"
        case .avenirNext: "AvenirNext-Regular"
        case .helveticaNeue: "HelveticaNeue"
        case .montserrat: "Montserrat-Regular"
        case .georgia: "Georgia"
        case .playfairDisplay: "PlayfairDisplay-Regular"
        case .bodoni: "BodoniSvtyTwoITCTT-Book"
        case .dinCondensed: "DINCondensed-Bold"
        case .oswald: "Oswald-Regular"
        case .barlowCondensed: "BarlowCondensed-Regular"
        case .futura: "Futura-Medium"
        case .menlo: "Menlo-Regular"
        case .jetBrainsMono: "JetBrainsMono-Regular"
        }
    }
}

/// Device-local app chrome. Independent of both player themes and navigation.
@MainActor @Observable
final class KyroAppAppearanceStore {
    static let shared = KyroAppAppearanceStore()
    static let key = "kyrox.appAppearance.v1"
    @ObservationIgnored private let defaults: UserDefaults
    private(set) var selection: KyroAppAppearance
    private static let fontKey = "kyrox.interfaceTypography.v1"
    private(set) var font: KyroAppFont

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        font = defaults.string(forKey: Self.fontKey).flatMap(KyroAppFont.init(rawValue:)) ?? .system
        selection = defaults.string(forKey: Self.key).flatMap(KyroAppAppearance.init(rawValue:)) ?? .signature
    }

    func select(_ appearance: KyroAppAppearance) {
        guard selection != appearance else { return }
        defaults.set(appearance.rawValue, forKey: Self.key)
        selection = appearance
    }

    func selectFont(_ choice: KyroAppFont) {
        guard choice != font else { return }
        defaults.set(choice.rawValue, forKey: Self.fontKey)
        font = choice
    }

    func fontBackupSetting() -> BackupSetting {
        func decodeFont(_ value: BackupValue) -> KyroAppFont? {
            guard case .string(let raw) = value else { return nil }
            return KyroAppFont(rawValue: raw)
        }
        return BackupSetting(id: "general.appFont", group: .general, title: "App Font",
                             validate: { decodeFont($0) != nil },
                             read: { .string(self.font.rawValue) },
                             write: { value in
                                 guard let font = decodeFont(value) else { throw InvalidAppearance() }
                                 self.selectFont(font)
                             },
                             label: { decodeFont($0)?.title ?? "Unsupported font" })
    }

    func backupSetting() -> BackupSetting {
        BackupSetting(id: "general.appAppearance", group: .general, title: "App Appearance",
                      validate: { Self.decode($0) != nil },
                      read: { .string(self.selection.rawValue) },
                      write: { value in
                          guard let appearance = Self.decode(value) else { throw InvalidAppearance() }
                          self.select(appearance)
                      },
                      label: { Self.decode($0)?.title ?? "Unsupported appearance" })
    }

    private struct InvalidAppearance: Error {}

    private static func decode(_ value: BackupValue) -> KyroAppAppearance? {
        guard case .string(let raw) = value else { return nil }
        return KyroAppAppearance(rawValue: raw)
    }
}
#endif
