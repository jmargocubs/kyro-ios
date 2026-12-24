#if os(iOS) || KYRO_STANDALONE_TESTS
import CryptoKit
import Foundation

/// CryptoKit primitives for the jointly approved Direct Sync v1 pairing contract.
/// QR/handshake validation, AEAD frame layout, replay state, snapshot validation,
/// and data import are implemented in separate types.
enum KyroDirectSyncCryptoPrimitives {
    enum Role: Sendable {
        case phone
        case television
    }

    struct Transcript: Equatable, Sendable {
        let sessionID: UUID
        /// Exact canonical QR bytes that both peers parsed; never reconstructed from UI fields.
        let canonicalQRBytes: Data
        let televisionNonce: Data
        let phoneNonce: Data
        let televisionPublicKey: Data
        let phonePublicKey: Data

        init(sessionID: UUID,
             canonicalQRBytes: Data,
             televisionNonce: Data,
             phoneNonce: Data,
             televisionPublicKey: Data,
             phonePublicKey: Data) throws {
            guard canonicalQRBytes.count > 0, canonicalQRBytes.count <= 2_048,
                  televisionNonce.count == 32, phoneNonce.count == 32,
                  televisionPublicKey.count == 32, phonePublicKey.count == 32,
                  !Self.isZero(sessionID) else {
                throw Error.invalidTranscript
            }
            self.sessionID = sessionID
            self.canonicalQRBytes = canonicalQRBytes
            self.televisionNonce = televisionNonce
            self.phoneNonce = phoneNonce
            self.televisionPublicKey = televisionPublicKey
            self.phonePublicKey = phonePublicKey
        }

        var bindingBytes: Data {
            var data = Data("kyro-direct-sync/v1/transcript\0".utf8)
            Self.appendField(Data([0, 1]), to: &data)
            Self.appendField(Data(sessionID.uuidString.lowercased().utf8), to: &data)
            Self.appendField(canonicalQRBytes, to: &data)
            Self.appendField(televisionNonce, to: &data)
            Self.appendField(phoneNonce, to: &data)
            Self.appendField(televisionPublicKey, to: &data)
            Self.appendField(phonePublicKey, to: &data)
            return data
        }

        private static func appendField(_ field: Data, to data: inout Data) {
            let length = UInt32(field.count)
            data.append(UInt8((length >> 24) & 0xff))
            data.append(UInt8((length >> 16) & 0xff))
            data.append(UInt8((length >> 8) & 0xff))
            data.append(UInt8(length & 0xff))
            data.append(field)
        }

        private static func isZero(_ id: UUID) -> Bool {
            id.uuidString.replacingOccurrences(of: "-", with: "").allSatisfy { $0 == "0" }
        }
    }

    struct SessionKeys {
        let phoneToTelevision: SymmetricKey
        let televisionToPhone: SymmetricKey
        /// A short comparison code only; it is not an authentication secret or a key.
        let shortAuthenticationString: String
    }

    enum Error: Swift.Error, Equatable {
        case invalidTranscript
        case localKeyDoesNotMatchTranscript
        case peerKeyDoesNotMatchTranscript
        case missingCombinedCiphertext
    }

    static func makeEphemeralKey() -> Curve25519.KeyAgreement.PrivateKey {
        Curve25519.KeyAgreement.PrivateKey()
    }

    static func deriveSessionKeys(
        localPrivateKey: Curve25519.KeyAgreement.PrivateKey,
        peerPublicKeyBytes: Data,
        role: Role,
        transcript: Transcript
    ) throws -> SessionKeys {
        let localExpected = role == .phone ? transcript.phonePublicKey : transcript.televisionPublicKey
        let peerExpected = role == .phone ? transcript.televisionPublicKey : transcript.phonePublicKey
        guard localPrivateKey.publicKey.rawRepresentation == localExpected else {
            throw Error.localKeyDoesNotMatchTranscript
        }
        guard peerPublicKeyBytes == peerExpected else { throw Error.peerKeyDoesNotMatchTranscript }

        let peerPublicKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerPublicKeyBytes)
        let sharedSecret = try localPrivateKey.sharedSecretFromKeyAgreement(with: peerPublicKey)
        let salt = Data(SHA256.hash(data: transcript.bindingBytes))

        func derive(_ label: String) -> SymmetricKey {
            sharedSecret.hkdfDerivedSymmetricKey(
                using: SHA256.self,
                salt: salt,
                sharedInfo: Data(label.utf8),
                outputByteCount: 32)
        }

        let codeKey = derive("kyro-direct-sync/v1/sas")
        let codeBytes = codeKey.withUnsafeBytes { Array($0.prefix(4)) }
        let codeValue = codeBytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) } % 1_000_000
        let digits = String(codeValue)
        let sas = String(repeating: "0", count: 6 - digits.utf8.count) + digits

        return SessionKeys(
            phoneToTelevision: derive("kyro-direct-sync/v1/aead/ios-to-tvos"),
            televisionToPhone: derive("kyro-direct-sync/v1/aead/tvos-to-ios"),
            shortAuthenticationString: sas)
    }

    /// AES.GCM uses a fresh CryptoKit-generated nonce. The not-yet-approved transport must
    /// bind sequence/type/direction as AAD, enforce replay/expiry, and reject nonce reuse.
    static func seal(_ plaintext: Data, using key: SymmetricKey, authenticating aad: Data) throws -> Data {
        let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: aad)
        guard let combined = sealed.combined else { throw Error.missingCombinedCiphertext }
        return combined
    }

    static func open(_ combined: Data, using key: SymmetricKey, authenticating aad: Data) throws -> Data {
        let sealed = try AES.GCM.SealedBox(combined: combined)
        return try AES.GCM.open(sealed, using: key, authenticating: aad)
    }
}
#endif
