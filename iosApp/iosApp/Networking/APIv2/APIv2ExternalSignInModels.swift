import Foundation

/// One entry of `GET /api/v2/auth/providers`.
struct APIv2AuthProvider: Decodable, Hashable, Sendable {
    let id: String
    let displayName: String
    /// `credentials` (password, sent to `login`), `oauth` (the handshake) or
    /// `network` (the provider's network says who owns the device). Other
    /// modes are ignored.
    let mode: String
    let `default`: Bool
    /// Absent when the provider ships no icon. May be site-relative.
    var iconUrl: String? = nil
    /// Absent for the built-in provider.
    var installationId: String? = nil
    /// The native start (`startNativeOAuthLogin`) as a path below the
    /// server base. The app opens it on the saved base URL; an oauth
    /// provider without it offers no browser sign-in.
    var nativeStartPath: String? = nil
    /// `signInWithNetworkIdentity` as a path below the server base, for a
    /// network provider. The app posts `{}` to it on the saved base URL.
    var networkSignInPath: String? = nil
    /// Who the network provider says owns this device, for the "Continue as"
    /// label. It authorizes nothing: the sign-in asks the provider again.
    var networkIdentity: APIv2AuthProviderNetworkIdentity? = nil

    var isOAuth: Bool { mode == "oauth" }
    var isCredentials: Bool { mode == "credentials" }
    /// Listed only to a request that came through the provider's own network
    /// (for Tailscale: the saved address is the server's tailnet name and
    /// this device is on the tailnet).
    var isNetwork: Bool { mode == "network" }
}

/// `network_identity` of a network provider: the device owner's names at
/// the provider. Either may be empty.
struct APIv2AuthProviderNetworkIdentity: Decodable, Hashable, Sendable {
    var displayName: String? = nil
    var username: String? = nil

    /// The name to show: the display name, else the username. Nil when both
    /// are empty.
    var name: String? {
        for value in [displayName, username] {
            if let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty { return trimmed }
        }
        return nil
    }
}

/// `GET /api/v2/auth/providers`.
struct APIv2AuthProviders: Decodable, Sendable {
    let items: [APIv2AuthProvider]
    /// Whether any listed provider takes a username and password. Absent
    /// from servers that predate external sign-in, which always took one.
    var passwordLogin: Bool? = nil
}

/// `GET /api/v2/auth/oauth/capabilities`. Only the app-relevant members are
/// read; `native`, `linking` and `select_account` are absent from servers
/// that predate them.
struct APIv2OAuthCapabilities: Decodable, Equatable, Sendable {
    let state: String
    var native: Bool? = nil
    var linking: Bool? = nil
    /// Whether the native start accepts `prompt=select_account`, which asks
    /// the provider to let the person choose another provider account.
    var selectAccount: Bool? = nil

    var supportsNative: Bool { state == "available" && native == true }
    var supportsLinking: Bool { supportsNative && linking == true }
    var supportsSelectAccount: Bool { state == "available" && selectAccount == true }
}

/// `GET /api/v2/auth/external-sign-in/capabilities`, the members the account
/// screen reads. `credentials_linking`, `network_sign_in` and
/// `network_link_keeps_password` are absent from servers that predate them.
struct APIv2ExternalSignInCapabilities: Decodable, Equatable, Sendable {
    let state: String
    var identities: Bool? = nil
    /// Whether `linkAccountIdentityWithCredentials` links a directory (LDAP)
    /// account from the directory username and password.
    var credentialsLinking: Bool? = nil
    /// Whether `signInWithNetworkIdentity` and `linkAccountIdentityWithNetwork`
    /// are served. Whether this device may use them is discovery's answer: it
    /// lists a network provider only over that provider's network.
    var networkSignIn: Bool? = nil
    /// Whether `linkAccountIdentityWithNetwork` keeps the account's local
    /// password sign-in. Servers without it turn the password off on such a
    /// link.
    var networkLinkKeepsPassword: Bool? = nil

    var supportsIdentities: Bool { state == "available" && identities == true }
    var supportsCredentialsLinking: Bool { state == "available" && credentialsLinking == true }
    var supportsNetworkSignIn: Bool { state == "available" && networkSignIn == true }
    var keepsPasswordOnNetworkLink: Bool { supportsNetworkSignIn && networkLinkKeepsPassword == true }
}

/// One entry of `GET /api/v2/account/identities`.
struct APIv2AccountIdentity: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    let installationId: String
    /// Empty while that provider is not enabled. Unread by the app, so
    /// optional: its absence must not fail the identity list.
    let providerId: String?
    /// Empty while that provider is not enabled.
    let providerName: String
    let username: String
    let email: String
    let displayName: String
    let linkedAt: Date
    var lastSignInAt: Date? = nil

    /// What the account screen shows for who this identity is at the
    /// provider: the username, else the email, else the display name.
    var accountLabel: String {
        for value in [username, email, displayName] {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }
}

struct APIv2AccountIdentities: Decodable, Sendable {
    let items: [APIv2AccountIdentity]
    /// Whether `deleteAccountIdentity` would disconnect an identity now: the
    /// account has another identity, or its local password still signs in,
    /// and the server lets the profile that asked disconnect it.
    /// Absent from servers that predate it; the server still refuses the
    /// last way to sign in either way.
    var canUnlink: Bool? = nil
}

/// `POST /api/v2/account/identities/link-ticket`.
struct APIv2IdentityLinkTicket: Decodable, Sendable {
    let ticket: String
    let expiresAt: Date
}

/// `POST /api/v2/auth/oauth/complete` answers the login token pair plus the
/// flow's return path, which apps ignore. Presentation lives in
/// ``KyroSignInOptions`` / ``KyroLoginTokens`` (clean-room); wire stays here.
typealias APIv2OAuthCompletion = APIv2LoginTokens
