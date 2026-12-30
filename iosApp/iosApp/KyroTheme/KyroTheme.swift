import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Kyro X's approved Crimson Noir palette as semantic roles (Build 121; it
/// replaces the C3 electric blue). Live TV, Kyro's floating navigation and
/// glass, Sports Hub, Home controls and the iPhone app shell all draw from
/// here, so Media Server and Live TV read as one app. Values come from the
/// independent Kyro X theme (`KyroThemePalette.crimsonNoir`).
///
/// Kyro-owned and platform-neutral (it sits outside `Kyro/`, which only the
/// iOS target builds), because Live TV also compiles for tvOS and macOS.
/// These are Kyro tokens, not upstream ones. Artwork, channel logos and provider branding are never
/// tinted with these, and the warning, error and success colours stay Silo's.
enum KyroTheme {
    // MARK: Brand values

    /// Crimson (`accent`): filled controls with white content (white on it 8.6:1).
    static let accent = Color(hex: "#8C263B")
    /// Crimson Noir highlight for text, icons, tints and thin indicators on
    /// black (7.1:1 on black, 4.6:1 on #2C2C2E). `accent` itself is too dark
    /// for text on black.
    static let accentInk = Color(hex: "#F06A7C")
    /// Crimson Noir secondary accent: selected fills and gradients.
    static let secondary = Color(hex: "#B53B4D")
    /// Deep crimson for glass depth and glows.
    static let depth = Color(hex: "#4A1424")
    /// Pink-red, reserved for LIVE.
    static let live = Color(hex: "#F50B4F")
    /// Orange, a restrained secondary highlight (favorites). Never navigation.
    static let highlight = Color(hex: "#FD7403")

    // MARK: Surfaces

    /// Cinematic black.
    static let background = Color(hex: "#000000")
    /// Opaque glass for Reduce Transparency: Crimson Noir surface.
    static let glassOpaque = Color(hex: "#1F0E14")
    /// The crimson cast laid over clear-glass material.
    static let glassTint = depth.opacity(0.42)
    /// Metallic silver rim shared by every Kyro glass edge.
    static let glassRim = LinearGradient(colors: [Color.white.opacity(0.42), Color.white.opacity(0.08),
                                                  accentInk.opacity(0.3)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)

    // MARK: Text

    /// Primary text and icons: white.
    static let textPrimary = Color.white
    /// Crimson Noir secondary text (9.4:1 on black).
    static let textSecondary = Color(hex: "#C7A5AA")
    /// Metallic silver for brand marks and resting icons.
    static let silver = Color(hex: "#E4E8F0")

    // MARK: Selection

    /// Fill behind a selected chip or pill.
    static let selectedFill = secondary.opacity(0.38)
    /// Border of a selected chip or pill.
    static let selectedBorder = accentInk.opacity(0.55)
    /// The active destination's gradient in Kyro's navigation.
    static let activeGradient = LinearGradient(colors: [secondary, accent], startPoint: .top, endPoint: .bottom)

    /// The interactive tint for the app shell: crimson ink on iPhone and
    /// iPad, Silo's near-white elsewhere (Apple TV focus and the Mac keep theirs).
    static var shellTint: Color {
        #if os(iOS)
        accentInk
        #else
        Color.siloOnSurface
        #endif
    }
}

#if os(iOS)
/// The approved Build 135 Podcast finish, shared by app presentation only.
/// Player themes use the same pigments without observing app appearance.
enum KyroSignature {
    static let crimson = Color(red: 0.90, green: 0.14, blue: 0.23)
    static let crimsonDeep = Color(red: 0.56, green: 0.055, blue: 0.12)
    static let burgundy = Color(red: 0.23, green: 0.03, blue: 0.06)
    static let night = Color(red: 0.04, green: 0.016, blue: 0.024)
    static let card = Color(red: 0.17, green: 0.035, blue: 0.06)
    static let ink = KyroTheme.accentInk
    static let primary = Color.white
    static let secondary = Color.white.opacity(0.76)
    static let border = Color.white.opacity(0.16)
    static let separator = Color.white.opacity(0.12)
    static let navigation = card
    static let button = crimsonDeep
    static let search = Color.white.opacity(0.08)
    static let selected = crimsonDeep
    static let discovery = LinearGradient(stops: [
        .init(color: crimsonDeep, location: 0), .init(color: burgundy, location: 0.45),
        .init(color: night, location: 1)
    ], startPoint: .top, endPoint: .bottom)
    static let spotlight = RadialGradient(colors: [crimson.opacity(0.32), .clear], center: .top,
                                           startRadius: 0, endRadius: 380)
    static let featureStops: [Gradient.Stop] = [
        .init(color: burgundy, location: 0), .init(color: card, location: 0.35),
        .init(color: night, location: 0.85)
    ]
    static let feature = LinearGradient(stops: featureStops, startPoint: .top, endPoint: .bottom)
    static let dense = LinearGradient(colors: [card, night, night], startPoint: .top, endPoint: .bottom)
}

enum KyroPageFinish { case dense, feature, discovery }

/// Home's opaque, stationary Signature wash. Install its three unchanged
/// color stops once, on a single compositor layer with no scroll inputs,
/// bitmap generation, or per-scroll SwiftUI gradient updates.
struct KyroFixedSignatureFeatureSurface: UIViewRepresentable {
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isOpaque = true
        view.isUserInteractionEnabled = false
        let gradient = view.layer as! CAGradientLayer // Surface owns its backing-layer type.
        gradient.isOpaque = true
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        gradient.colors = KyroSignature.featureStops.map { UIColor($0.color).cgColor }
        gradient.locations = KyroSignature.featureStops.map { NSNumber(value: Double($0.location)) }
        return view
    }

    func updateUIView(_ uiView: Surface, context: Context) {}

    final class Surface: UIView {
        override class var layerClass: AnyClass { CAGradientLayer.self }
    }
}

struct KyroSignatureBackdrop: View {
    var finish: KyroPageFinish

    var body: some View {
        Group {
            switch finish {
            case .dense: KyroSignature.dense
            case .feature: KyroSignature.feature
            case .discovery: KyroSignature.discovery.overlay { KyroSignature.spotlight }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension KyroAppAppearance {
    var panel: Color {
        switch self {
        case .cinema: Color(hex: "#291921")
        case .studio: Color(hex: "#1A1C23")
        case .oled: .black
        case .signature: KyroSignature.card
        case .classicDark: .siloGroupedCell
        }
    }

    var customCanvas: Bool { self == .cinema || self == .studio }

    func surfaceRadius(_ base: CGFloat) -> CGFloat {
        guard base == KyroDesign.Radius.card else { return base }
        return self == .studio ? 7 : (self == .cinema ? 18 : base)
    }

    @ViewBuilder var canvas: some View {
        if self == .cinema {
            LinearGradient(colors: [Color(hex: "#461922"), Color(hex: "#160E14"), Color(hex: "#100B0F")],
                           startPoint: .topTrailing, endPoint: .bottomLeading)
        } else {
            Color(hex: "#0B0D12")
        }
    }
}

extension KyroAppFont {
    var design: Font.Design? {
        switch self {
        case .system: nil
        case .rounded: .rounded
        case .serif: .serif
        case .mono: .monospaced
        default: nil
        }
    }

    @MainActor static let available = allCases.filter { face in
        guard let name = face.postScriptName else { return true }
        return UIFont(name: name, size: 17) != nil
    }

    func styled(_ fallback: Font, size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        guard let name = postScriptName else { return fallback }
        return .custom(name, size: size, relativeTo: style)
    }
}

struct KyroInterfaceTypography: ViewModifier {
    func body(content: Content) -> some View {
        let face = KyroAppAppearanceStore.shared.font
        content.font(face.postScriptName.map { Font.custom($0, size: 17, relativeTo: .body) })
            .fontDesign(face.design)
    }
}

private struct KyroEditorialHeading: ViewModifier {
    func body(content: Content) -> some View {
        let theme = KyroAppAppearanceStore.shared.selection
        let face = KyroAppAppearanceStore.shared.font
        let heading = theme == .studio ? face.styled(.subheadline, size: 15, relativeTo: .subheadline).bold()
            : (theme == .cinema ? face.styled(.title2, size: 22, relativeTo: .title2).bold()
                : face.styled(.title3, size: 20, relativeTo: .title3).weight(.semibold))
        content
            .font(heading)
            .textCase(theme == .studio ? .uppercase : nil)
            .tracking(theme == .studio ? 1.1 : 0)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Shared button/search chrome. A leaf reader, not a shell preference.
struct KyroControlSurface: View {
    var selected = false
    var cornerRadius: CGFloat = KyroDesign.Radius.card
    private let appearance = KyroAppAppearanceStore.shared

    var body: some View {
        let signature = appearance.selection == .signature
        let oled = appearance.selection.isOLED
        let theme = appearance.selection
        let radius = theme.surfaceRadius(cornerRadius)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if theme.customCanvas {
            shape.fill(selected ? (theme == .studio ? Color(hex: "#673733") : KyroTheme.accent) : theme.panel)
        } else {
            shape.fill(selected ? (signature ? KyroSignature.selected
                                          : (oled ? Color.white.opacity(0.16) : KyroTheme.selectedFill))
                            : (signature ? KyroSignature.search
                                         : (oled ? Color.white.opacity(0.06) : Color.siloChromeRestingFill)))
            .overlay(shape.strokeBorder(signature ? KyroSignature.border
                                                  : (oled ? Color.white.opacity(0.12) : Color.siloChromeRestingBorder)))
        }
    }
}

struct KyroVisualSettings: View {
    private let appearance = KyroAppAppearanceStore.shared

    var body: some View {
        List {
            Section {
                Picker("App Appearance", selection: Binding(get: { appearance.selection }, set: appearance.select)) {
                    ForEach(KyroAppAppearance.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                .accessibilityIdentifier("kyroAppAppearance")
                .kyroSettingsRowSurface()
            }
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Continue Watching").kyroSectionHeading()
                    Text("Season 1 · Episode 3 · 24 min left")
                        .foregroundStyle(Color.siloSecondaryText)
                }
                .padding(.vertical, 6)
                .kyroSettingsRowSurface()
            } header: {
                Text("Preview")
            }
            Section {
                ForEach(KyroAppFont.available) { face in
                    let selected = face == appearance.font
                    Button {
                        appearance.selectFont(face)
                    } label: {
                        HStack {
                            Text(face.title)
                                .font(face.styled(.body, size: 17, relativeTo: .body))
                                .fontDesign(face.design)
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(KyroTheme.accentInk)
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: KyroDesign.minimumTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("kyroAppFont." + face.rawValue)
                    .kyroSettingsRowSurface()
                }
            } header: {
                Text("App Font")
            } footer: {
                Text("Follows your device’s text size. Subtitles use their own settings.")
            }
            Section {
                Button("Reset Visual Settings") {
                    appearance.select(.signature)
                    appearance.selectFont(.system)
                }
                .kyroSettingsRowSurface()
            }
        }
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(SettingsBackdrop())
        .navigationTitle("Visual Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct KyroSettingsRowSurface: View {
    private let appearance = KyroAppAppearanceStore.shared

    var body: some View {
        appearance.selection.panel
    }
}

extension View {
    func kyroSettingsRowSurface() -> some View {
        listRowBackground(KyroSettingsRowSurface())
    }

    func kyroSearchSurface() -> some View {
        padding(.horizontal, KyroDesign.Space.inset)
            .frame(minHeight: KyroDesign.controlHeight)
            .background { KyroControlSurface() }
    }

    func kyroChip(selected: Bool) -> some View {
        font(KyroDesign.TypeRole.control)
            .foregroundStyle(Color.siloOnSurface)
            .padding(.horizontal, KyroDesign.Space.inset)
            .frame(minHeight: 40)
            .background { KyroControlSurface(selected: selected, cornerRadius: 22) }
            .frame(minHeight: KyroDesign.minimumTouch)
            .contentShape(Rectangle())
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
#else
extension View {
    func kyroSettingsRowSurface() -> some View {
        listRowBackground(Color.siloGroupedCell)
    }

    func kyroSearchSurface() -> some View {
        padding(.horizontal, 12).frame(minHeight: 40)
            .background(Color.siloSurfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
#endif

extension View {
    @MainActor
    func kyroCaptionFont(_ fallback: Font, size: CGFloat, style: Font.TextStyle, title: Bool = false) -> some View {
        #if os(iOS)
        let face = KyroAppAppearanceStore.shared.font
        let font = face.styled(fallback, size: size, relativeTo: style)
        return self.font(title && face.postScriptName != nil ? font.weight(.semibold) : font)
        #else
        return self.font(fallback)
        #endif
    }

    func kyroSectionHeading() -> some View {
        #if os(iOS)
        modifier(KyroEditorialHeading())
        #else
        font(.siloHeadline)
        #endif
    }

    func kyroReadingColumn() -> some View {
        #if os(iOS)
        multilineTextAlignment(.center)
            .frame(maxWidth: KyroDesign.readingWidth)
            .padding(.horizontal, KyroDesign.Space.inset)
        #else
        self
        #endif
    }

    func kyroStateSymbol() -> some View {
        font(.largeTitle).accessibilityHidden(true)
    }
}

#if os(iOS)
extension KyroDesign {
    enum TypeRole {
        static let section = Font.title3.weight(.semibold)
        static let control = Font.subheadline.weight(.semibold)
    }

    static let controlHeight: CGFloat = 48
    static let readingWidth: CGFloat = 520

    static func transition(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.2)
    }
}

/// The surface behind the Radio and Podcast mini-players.
///
/// Build 140: in the Kyro Signature appearance the floating card (`.card`, on
/// pushed Radio and Podcast pages and the iOS 18 tab bar) is a near-opaque
/// crimson-black surface with one hairline edge and a soft shadow. Build 139
/// stacked a 78% burgundy fill on top of the backdrop-sampling Silo glass and
/// drew two borders, so scrolling rows showed through the titles and the
/// glass re-blurred every frame. The iOS 26 tab accessory (`.accessory`)
/// keeps the system's Liquid Glass with a light crimson cast. The Classic
/// appearance keeps Silo's own chrome unchanged.
struct KyroAudioMiniChrome: ViewModifier {
    let style: NowPlayingBarStyle
    private let appearance = KyroAppAppearanceStore.shared

    static let cornerRadius: CGFloat = 16

    func body(content: Content) -> some View {
        if appearance.selection == .signature {
            switch style {
            case .card:
                let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                content
                    .background {
                        shape.fill(LinearGradient(colors: [KyroSignature.burgundy, KyroSignature.card],
                                                  startPoint: .top, endPoint: .bottom))
                            .opacity(0.97)
                            .overlay(shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75))
                            .shadow(color: .black.opacity(0.45), radius: 12, y: 5)
                            .allowsHitTesting(false)
                    }
            case .accessory:
                content.background {
                    Capsule().fill(KyroSignature.burgundy.opacity(0.36)).allowsHitTesting(false)
                }
            }
        } else if appearance.selection.isOLED || appearance.selection.customCanvas {
            switch style {
            case .card:
                let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                content
                    .background {
                        shape.fill(appearance.selection.panel)
                            .overlay(shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75))
                            .shadow(color: .black.opacity(0.45), radius: 12, y: 5)
                            .allowsHitTesting(false)
                    }
            case .accessory:
                content.background {
                    Capsule().fill(appearance.selection.panel.opacity(0.86)).allowsHitTesting(false)
                }
            }
        } else {
            content.modifier(NowPlayingBarChrome(style: style))
        }
    }
}

/// Build 140: one layout for the Radio and Podcast mini-players, so artwork,
/// text and the control line up the same way on every page.
enum KyroAudioMiniLayout {
    static func artworkSize(inline: Bool) -> CGFloat { inline ? 32 : 44 }
    static let artworkDecodeSize: CGFloat = 46
    static let spacing: CGFloat = 12
    /// The visible control circle; the tap target stays 44 pt.
    static let controlSize: CGFloat = 40
    static func verticalPadding(inline: Bool) -> CGFloat { inline ? 4 : 8 }
    static let horizontalPadding: CGFloat = 12
    /// Card margins: inside the page gutters, and a gap above the search bar or pills.
    static let cardSideMargin: CGFloat = 12
    static let cardBottomMargin: CGFloat = 6
}
#endif
