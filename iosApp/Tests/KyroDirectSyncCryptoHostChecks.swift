#if KYRO_STANDALONE_TESTS
import CryptoKit
import Foundation

enum KyroDirectSyncCryptoHostChecks {
    static func run() throws {
        let phone = KyroDirectSyncCryptoPrimitives.makeEphemeralKey()
        let television = KyroDirectSyncCryptoPrimitives.makeEphemeralKey()
        let context = try transcript(phone: phone.publicKey.rawRepresentation,
                                     television: television.publicKey.rawRepresentation)

        let phoneKeys = try KyroDirectSyncCryptoPrimitives.deriveSessionKeys(
            localPrivateKey: phone,
            peerPublicKeyBytes: television.publicKey.rawRepresentation,
            role: .phone,
            transcript: context)
        let televisionKeys = try KyroDirectSyncCryptoPrimitives.deriveSessionKeys(
            localPrivateKey: television,
            peerPublicKeyBytes: phone.publicKey.rawRepresentation,
            role: .television,
            transcript: context)

        try expect(phoneKeys.shortAuthenticationString == televisionKeys.shortAuthenticationString,
                   "both peers derive the same short comparison string")
        try expect(phoneKeys.shortAuthenticationString.utf8.count == 6
                   && phoneKeys.shortAuthenticationString.utf8.allSatisfy { (0x30...0x39).contains($0) },
                   "comparison string is exactly six ASCII digits")
        try expect(bytes(phoneKeys.phoneToTelevision) == bytes(televisionKeys.phoneToTelevision),
                   "iOS-to-tvOS directional key agrees")
        try expect(bytes(phoneKeys.televisionToPhone) == bytes(televisionKeys.televisionToPhone),
                   "tvOS-to-iOS directional key agrees")
        try expect(bytes(phoneKeys.phoneToTelevision) != bytes(phoneKeys.televisionToPhone),
                   "directional keys are domain separated")

        let aad = Data("host-only-aad".utf8)
        let message = Data("synthetic direct-sync payload".utf8)
        let sealed = try KyroDirectSyncCryptoPrimitives.seal(
            message, using: phoneKeys.phoneToTelevision, authenticating: aad)
        let opened = try KyroDirectSyncCryptoPrimitives.open(
            sealed, using: televisionKeys.phoneToTelevision, authenticating: aad)
        try expect(opened == message, "authenticated synthetic payload round-trips")

        do {
            _ = try KyroDirectSyncCryptoPrimitives.open(
                sealed, using: televisionKeys.phoneToTelevision, authenticating: Data("wrong-aad".utf8))
            throw Failure.failed("wrong AAD unexpectedly authenticated")
        } catch is Failure {
            throw Failure.failed("wrong AAD unexpectedly authenticated")
        } catch {
            // AES-GCM authentication correctly rejected the altered context.
        }

        let attacker = KyroDirectSyncCryptoPrimitives.makeEphemeralKey()
        do {
            _ = try KyroDirectSyncCryptoPrimitives.deriveSessionKeys(
                localPrivateKey: attacker,
                peerPublicKeyBytes: television.publicKey.rawRepresentation,
                role: .phone,
                transcript: context)
            throw Failure.failed("wrong local peer identity unexpectedly matched transcript")
        } catch KyroDirectSyncCryptoPrimitives.Error.localKeyDoesNotMatchTranscript {
            // The transcript binds the expected iPhone ephemeral public key.
        }

        let alteredContext = try transcript(phone: phone.publicKey.rawRepresentation,
                                            television: television.publicKey.rawRepresentation,
                                            qr: Data("different-canonical-qr".utf8))
        let alteredKeys = try KyroDirectSyncCryptoPrimitives.deriveSessionKeys(
            localPrivateKey: phone,
            peerPublicKeyBytes: television.publicKey.rawRepresentation,
            role: .phone,
            transcript: alteredContext)
        try expect(bytes(phoneKeys.phoneToTelevision) != bytes(alteredKeys.phoneToTelevision),
                   "QR transcript changes the derived session keys")

        do {
            _ = try KyroDirectSyncCryptoPrimitives.Transcript(
                sessionID: UUID(), canonicalQRBytes: Data("qr".utf8),
                televisionNonce: Data(repeating: 1, count: 31), phoneNonce: Data(repeating: 2, count: 32),
                televisionPublicKey: television.publicKey.rawRepresentation,
                phonePublicKey: phone.publicKey.rawRepresentation)
            throw Failure.failed("malformed nonce unexpectedly accepted")
        } catch KyroDirectSyncCryptoPrimitives.Error.invalidTranscript {
            // Fixed nonce/key widths are checked before ECDH or HKDF.
        }

        print("KyroDirectSyncCryptoHostChecks: 10 checks passed")
    }

    private static func transcript(phone: Data, television: Data, qr: Data = Data("canonical-qr-fixture".utf8)) throws
        -> KyroDirectSyncCryptoPrimitives.Transcript {
        try KyroDirectSyncCryptoPrimitives.Transcript(
            sessionID: UUID(uuidString: "11111111-2222-4333-8444-555555555555")!,
            canonicalQRBytes: qr,
            televisionNonce: Data(repeating: 0x11, count: 32),
            phoneNonce: Data(repeating: 0x22, count: 32),
            televisionPublicKey: television,
            phonePublicKey: phone)
    }

    private static func bytes(_ key: SymmetricKey) -> Data {
        key.withUnsafeBytes { Data($0) }
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else { throw Failure.failed(message) }
    }

    enum Failure: Error { case failed(String) }
}
#endif
