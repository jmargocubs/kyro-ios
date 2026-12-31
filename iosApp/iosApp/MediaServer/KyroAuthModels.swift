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
