import Foundation

// Clean-room auth domain types for Kyro X.
// Shaped from Silo Server `/api/v2/auth/*` behavior and public fixtures
// (login_ok, start_device_login_ok, poll_device_login_*, get_device_login_capability_ok).
// Wire DTOs (`APIv2LoginTokens`, `APIv2Device*`) stay inside the Silo adapter.

/// Account identity carried on a successful login token pair.
struct KyroLoginAccount: Hashable, Sendable, Codable {
    var id: String
    var username: String
}

/// Token pair from password, network-identity, OAuth, or device-login approval.
struct KyroLoginTokens: Hashable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresIn: Int64
    var user: KyroLoginAccount
}

/// Device / QR sign-in request as the client presents and polls it.
///
/// `deviceCode` is the TV-only poll secret and must never be shown.
/// `verificationUriComplete` is what the QR encodes.
struct KyroDeviceLoginStart: Equatable, Sendable {
    var deviceCode: String
    var userCode: String
    var matchCode: String
    var verificationUri: String
    var verificationUriComplete: String
    var expiresAt: Date
    var expiresIn: Int
    var interval: Int
    var deviceName: String
    var devicePlatform: String
    var clientPurpose: String?
    var temporary: Bool?
}

/// Status values from `POST /api/v2/auth/device/poll` and related cancel paths.
enum KyroDeviceLoginStatus: String, Sendable {
    case pending
    case approved
    case denied
    case expired
    case consumed
    case canceled
    case unknown

    init(raw: String) {
        self = KyroDeviceLoginStatus(rawValue: raw) ?? .unknown
    }
}

/// One poll answer for an open device-login request.
struct KyroDevicePoll: Equatable, Sendable {
    var status: String
    var pollAfter: Int
    /// Whether an approver has looked this pending request up.
    var opened: Bool?
    /// Pending request expiry on the server clock (absent on older servers).
    var expiresAt: Date?
    /// Present only on the first `approved` answer; install once.
    var tokens: KyroLoginTokens?
    var profileId: String
    var profileToken: String
    var temporary: Bool
    var sessionExpiresAt: Date?

    var loginStatus: KyroDeviceLoginStatus { KyroDeviceLoginStatus(raw: status) }

    /// The poll as the client may act on it: a known status, tokens present
    /// only on `approved`, and a temporary session carrying its expiry and
    /// profile proof. Throws the transitional wire contract error on breaks.
    func validated() throws -> KyroDevicePoll {
        guard ["pending", "approved", "denied", "expired", "consumed", "canceled"].contains(status) else {
            throw APIv2Error.incompleteAuthResponse
        }
        if status == "approved" {
            guard let tokens, !tokens.accessToken.isEmpty, !tokens.refreshToken.isEmpty,
                  !tokens.user.id.isEmpty,
                  !temporary || (sessionExpiresAt != nil && !profileId.isEmpty && !profileToken.isEmpty)
            else {
                throw APIv2Error.incompleteAuthResponse
            }
        } else if tokens != nil {
            throw APIv2Error.incompleteAuthResponse
        }
        return self
    }
}

/// Public device sign-in capability (`GET /api/v2/auth/device/capability`).
struct KyroDeviceLoginCapability: Equatable, Sendable {
    var revision: String
    var state: String
    var remotePlaybackHandoff: Bool
    var protocolVersions: [Int]
    /// Absent for an unauthenticated read.
    var allowed: Bool?
    /// Whether the device can withdraw its own request (`…/device/cancel`).
    var cancel: Bool?
    /// Whether polls report `opened` once an approver looked the request up.
    var openedSignal: Bool?
    /// Whether start takes `binding` and poll checks `binding_secret`.
    var sessionBinding: Bool?

    /// Whether this server offers device sign-in at all.
    var offersDeviceSignIn: Bool { state == "available" }
    var supportsCancel: Bool { offersDeviceSignIn && cancel == true }
    var supportsOpenedSignal: Bool { offersDeviceSignIn && openedSignal == true }
    var supportsSessionBinding: Bool { sessionBinding == true }

    func offersRemotePlaybackHandoff(protocolVersion: Int) -> Bool {
        state == "available"
            && allowed != false
            && remotePlaybackHandoff
            && protocolVersions.contains(protocolVersion)
    }
}

// MARK: - Provider discovery / sign-in options

/// Who a network provider says owns this device (display only; authorizes nothing).
struct KyroAuthProviderNetworkIdentity: Hashable, Sendable {
    var displayName: String?
    var username: String?

    /// Display name, else username. Nil when both are empty.
    var name: String? {
        for value in [displayName, username] {
            if let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }
}

/// One entry of `GET /api/v2/auth/providers` as the app presents it.
struct KyroAuthProvider: Hashable, Sendable, Identifiable {
    var id: String
    var displayName: String
    /// `credentials`, `oauth`, or `network`. Other modes are ignored at mapping.
    var mode: String
    var isDefault: Bool
    var iconURLString: String?
    var installationId: String?
    var nativeStartPath: String?
    var networkSignInPath: String?
    var networkIdentity: KyroAuthProviderNetworkIdentity?

    var isOAuth: Bool { mode == "oauth" }
    var isCredentials: Bool { mode == "credentials" }
    var isNetwork: Bool { mode == "network" }
}

/// OAuth handshake flags from `GET /api/v2/auth/oauth/capabilities`.
struct KyroOAuthCapabilities: Equatable, Sendable {
    var state: String
    var native: Bool?
    var linking: Bool?
    var selectAccount: Bool?

    var supportsNative: Bool { state == "available" && native == true }
    var supportsLinking: Bool { supportsNative && linking == true }
    var supportsSelectAccount: Bool { state == "available" && selectAccount == true }
}

/// What the sign-in screens offer for one server (provider discovery + OAuth doc).
struct KyroSignInOptions: Equatable, Sendable {
    /// Providers an app can sign in with through the system browser.
    let browserProviders: [KyroAuthProvider]
    /// Whether discovery says a password sign-in can succeed.
    let acceptsPasswords: Bool
    /// Whether a browser sign-in can ask the provider to choose another account.
    let supportsSelectAccount: Bool
    /// Every OAuth provider discovery lists (TV names them beside the password form).
    let oauthProviders: [KyroAuthProvider]
    /// Network providers with a usable sign-in path ("Continue as …").
    let networkProviders: [KyroAuthProvider]

    var showsPasswordForm: Bool { acceptsPasswords }

    var offersNoSignIn: Bool {
        !acceptsPasswords && browserProviders.isEmpty && networkProviders.isEmpty
    }

    /// Pre-discovery servers: password form only.
    static let passwordOnly = KyroSignInOptions(
        browserProviders: [],
        acceptsPasswords: true,
        supportsSelectAccount: false,
        oauthProviders: [],
        networkProviders: []
    )

    init(
        browserProviders: [KyroAuthProvider],
        acceptsPasswords: Bool,
        supportsSelectAccount: Bool,
        oauthProviders: [KyroAuthProvider]? = nil,
        networkProviders: [KyroAuthProvider] = []
    ) {
        self.browserProviders = browserProviders
        self.acceptsPasswords = acceptsPasswords
        self.supportsSelectAccount = supportsSelectAccount
        self.oauthProviders = oauthProviders ?? browserProviders
        self.networkProviders = networkProviders
    }

    /// Built from mapped provider list + OAuth capability (same rules as the wire discovery).
    init(providers: [KyroAuthProvider]?, passwordLogin: Bool?, oauth: KyroOAuthCapabilities?) {
        guard let providers else {
            self = .passwordOnly
            return
        }
        let native = oauth?.supportsNative == true
        browserProviders = native
            ? providers.filter { $0.isOAuth && Self.nativeStart(of: $0) != nil }
            : []
        acceptsPasswords = passwordLogin ?? true
        supportsSelectAccount = native && oauth?.supportsSelectAccount == true
        oauthProviders = providers.filter(\.isOAuth)
        networkProviders = providers.filter {
            $0.isNetwork && NetworkSignIn.apiPath(of: $0) != nil
        }
    }

    /// Native OAuth start relative to a server's base URL.
    struct NativeStart: Equatable, Sendable {
        let apiPath: String
        let queryItems: [URLQueryItem]
    }

    static func nativeStart(of provider: KyroAuthProvider) -> NativeStart? {
        ServerAuthPath.relative(provider.nativeStartPath, suffix: ServerAuthPath.nativeStart, allowsQuery: true)
            .map { NativeStart(apiPath: $0.apiPath, queryItems: $0.queryItems) }
    }

    static func buttonTitle(for provider: KyroAuthProvider) -> String {
        let name = provider.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "Sign in with single sign-on" }
        let lowered = name.lowercased()
        if ["sign in", "log in", "login", "continue with"].contains(where: { lowered.hasPrefix($0) }) {
            return name
        }
        return "Sign in with \(name)"
    }

    static func providerName(for provider: KyroAuthProvider) -> String {
        let name = provider.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["sign in with ", "log in with ", "login with ", "continue with "]
        where name.lowercased().hasPrefix(prefix) {
            let rest = String(name.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        return name.isEmpty ? "single sign-on" : name
    }

    static func iconURL(for provider: KyroAuthProvider, serverURL: String) -> URL? {
        guard let raw = provider.iconURLString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        let resolved: URL?
        if raw.hasPrefix("/") && !raw.hasPrefix("//") {
            resolved = URL(string: ServerRegistry.normalize(url: serverURL) + raw)
        } else {
            resolved = URL(string: raw)
        }
        guard let resolved, let scheme = resolved.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else { return nil }
        return resolved
    }
}

/// Login screen discovery state for the active server.
enum KyroSignInDiscovery: Equatable, Sendable {
    case loading
    case failed
    case loaded(KyroSignInOptions)

    var options: KyroSignInOptions? {
        if case .loaded(let options) = self { return options }
        return nil
    }
}

// MARK: - Account / me

/// `GET /api/v2/account/me` as the app uses it.
struct KyroAccount: Hashable, Sendable {
    var id: String
    var username: String
    var email: String?
    /// Wire role string (`admin`, `user`, …).
    var role: String
    var permissions: [String]?
    var downloadAllowed: Bool
    /// Temporary password an administrator set; absent on older servers.
    var passwordChangeRequired: Bool?

    var isAdmin: Bool { role.lowercased() == "admin" }
}

// MARK: - External sign-in / account identities / password

/// `GET /api/v2/auth/external-sign-in/capabilities` as the account screen reads it.
struct KyroExternalSignInCapabilities: Equatable, Sendable {
    var state: String
    var identities: Bool?
    /// Whether directory (LDAP) credentials can link an identity.
    var credentialsLinking: Bool?
    /// Whether network identity sign-in / link are served.
    var networkSignIn: Bool?
    /// Whether a network link keeps the account's local password sign-in.
    var networkLinkKeepsPassword: Bool?

    var supportsIdentities: Bool { state == "available" && identities == true }
    var supportsCredentialsLinking: Bool { state == "available" && credentialsLinking == true }
    var supportsNetworkSignIn: Bool { state == "available" && networkSignIn == true }
    var keepsPasswordOnNetworkLink: Bool { supportsNetworkSignIn && networkLinkKeepsPassword == true }
}

/// One linked provider identity on the account (`GET /api/v2/account/identities`).
struct KyroAccountIdentity: Hashable, Sendable, Identifiable {
    var id: String
    var installationId: String
    var providerId: String?
    var providerName: String
    var username: String
    var email: String
    var displayName: String
    var linkedAt: Date
    var lastSignInAt: Date? = nil

    /// Username, else email, else display name (what the account screen shows).
    var accountLabel: String {
        for value in [username, email, displayName] {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }
}

struct KyroAccountIdentities: Equatable, Sendable {
    var items: [KyroAccountIdentity]
    /// Whether disconnect is allowed now; absent on older servers.
    var canUnlink: Bool?
}

/// `POST /api/v2/account/identities/link-ticket` answer.
struct KyroIdentityLinkTicket: Equatable, Sendable {
    var ticket: String
    var expiresAt: Date
}

/// `GET /api/v2/account/password/capability` as the change-password form uses it.
struct KyroPasswordCapability: Equatable, Sendable {
    var state: String
    var allowed: Bool?
    var minimumPasswordLength: Int?
    var maximumPasswordBytes: Int?
}
