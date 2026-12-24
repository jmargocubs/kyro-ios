#if os(iOS) || KYRO_STANDALONE_TESTS
import CryptoKit
import Foundation

/// Wire-level iOS implementation of the jointly approved Direct Sync v1 primitives.
/// Export selection, platform transport, and import policy remain separate layers.
enum KyroDirectSyncProtocolV1 {
    static let protocolVersion = 1
    static let serviceType = "_kyrosync._tcp"
    static let maximumQRBytes = 2_048
    static let maximumHandshakeBytes = 1_024
    static let maximumFramePlaintextBytes = 16_384
    static let maximumPayloadBytes = 2_097_152
    static let maximumChunkDataBytes = 16_378
    static let maximumChunkCount = 129

    enum Error: Swift.Error, Equatable {
        case invalidJSON
        case nonCanonicalJSON
        case unexpectedFields
        case invalidQR
        case expired
        case invalidHandshake
        case invalidFrame
        case wrongDirection
        case sequenceViolation
        case nonceReuse
        case invalidChunk
        case digestMismatch
        case payloadTooLarge
    }

    struct QRPayload: Codable, Equatable, Sendable {
        let protocolVersion: Int
        let sessionID: String
        let sessionNonce: String
        let serviceInstance: String
        let serviceType: String
        let expiresAtUnixSeconds: UInt64
        let tvPublicKey: String

        var sessionUUID: UUID { UUID(uuidString: sessionID)! }
        var nonceBytes: Data { Self.decodeBase64URL(sessionNonce)! }
        var publicKeyBytes: Data { Self.decodeBase64URL(tvPublicKey)! }

        static func decode(_ bytes: Data, nowUnixSeconds: UInt64) throws -> QRPayload {
            guard bytes.count <= maximumQRBytes,
                  let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                  Set(object.keys) == Set(["protocolVersion", "sessionID", "sessionNonce", "serviceInstance", "serviceType", "expiresAtUnixSeconds", "tvPublicKey"])
            else { throw Error.invalidQR }
            let value: QRPayload
            do { value = try JSONDecoder().decode(QRPayload.self, from: bytes) }
            catch { throw Error.invalidQR }
            guard try CanonicalJSON.encode(value) == bytes else { throw Error.nonCanonicalJSON }
            guard value.protocolVersion == KyroDirectSyncProtocolV1.protocolVersion,
                  let uuid = UUID(uuidString: value.sessionID),
                  uuid.uuidString.lowercased() == value.sessionID,
                  value.sessionID != "00000000-0000-0000-0000-000000000000",
                  value.serviceType == KyroDirectSyncProtocolV1.serviceType,
                  !value.serviceInstance.isEmpty,
                  value.serviceInstance == value.serviceInstance.precomposedStringWithCanonicalMapping,
                  value.serviceInstance.utf8.count <= 63,
                  !value.serviceInstance.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
                  let nonce = Self.decodeBase64URL(value.sessionNonce), nonce.count == 32,
                  let key = Self.decodeBase64URL(value.tvPublicKey), key.count == 32,
                  value.expiresAtUnixSeconds > 0
            else { throw Error.invalidQR }
            guard nowUnixSeconds <= value.expiresAtUnixSeconds else { throw Error.expired }
            return value
        }

        static func decodeBase64URL(_ text: String) -> Data? {
            guard !text.contains("="),
                  text.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_").contains($0) })
            else { return nil }
            let base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            guard let data = Data(base64Encoded: base64 + String(repeating: "=", count: (4 - base64.count % 4) % 4)) else { return nil }
            let recoded = data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
            return recoded == text ? data : nil
        }

        static func base64URL(_ data: Data) -> String {
            data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        }
    }

    struct Hello: Codable, Equatable, Sendable {
        let type: String
        let protocolVersion: Int
        let sessionID: String
        let qrSHA256: String
        let phoneNonce: String
        let phonePublicKey: String

        init(qr: QRPayload, canonicalQR: Data, phoneNonce: Data, phonePublicKey: Data) {
            type = "hello"
            protocolVersion = KyroDirectSyncProtocolV1.protocolVersion
            sessionID = qr.sessionID
            qrSHA256 = CanonicalJSON.sha256Hex(canonicalQR)
            self.phoneNonce = QRPayload.base64URL(phoneNonce)
            self.phonePublicKey = QRPayload.base64URL(phonePublicKey)
        }

        func framed() throws -> Data { try HandshakeFrame.encode(self) }
    }

    struct HelloAck: Codable, Equatable, Sendable {
        let type: String
        let protocolVersion: Int
        let sessionID: String
        let qrSHA256: String
        let phoneNonce: String
        let tvNonce: String
        let tvPublicKey: String

        func validate(qr: QRPayload, qrBytes: Data, expectedPhoneNonce: Data) throws -> (tvNonce: Data, tvPublicKey: Data) {
            guard type == "hello-ack", protocolVersion == KyroDirectSyncProtocolV1.protocolVersion,
                  sessionID == qr.sessionID,
                  qrSHA256 == CanonicalJSON.sha256Hex(qrBytes),
                  let phone = QRPayload.decodeBase64URL(phoneNonce),
                  phone == expectedPhoneNonce,
                  let tvNonceBytes = QRPayload.decodeBase64URL(tvNonce), tvNonceBytes.count == 32,
                  let tvKeyBytes = QRPayload.decodeBase64URL(tvPublicKey), tvKeyBytes == qr.publicKeyBytes
            else { throw Error.invalidHandshake }
            return (tvNonceBytes, tvKeyBytes)
        }

    }

    enum Direction: UInt8, Sendable { case phoneToTelevision = 0, televisionToPhone = 1 }

    enum FrameType: UInt8, CaseIterable, Sendable {
        case sasConfirm = 1
        case offerSummary = 2
        case offerApproval = 3
        case snapshotChunk = 4
        case cancel = 5
        case reject = 6
        case commitAck = 7
    }

    struct NonceRegistry: Sendable {
        private var seen = Set<Data>()

        mutating func register(_ nonce: Data) throws {
            guard nonce.count == 12, seen.insert(nonce).inserted else { throw Error.nonceReuse }
        }
    }

    struct FrameHeader: Equatable, Sendable {
        let sessionID: UUID
        let direction: Direction
        let sequence: UInt64
        let type: FrameType

        var aad: Data {
            var data = Data([0, UInt8(KyroDirectSyncProtocolV1.protocolVersion)])
            data.append(Self.uuidNetworkBytes(sessionID))
            data.append(direction.rawValue)
            data.append(contentsOf: sequence.bigEndianBytes)
            data.append(type.rawValue)
            return data
        }

        static func uuidNetworkBytes(_ uuid: UUID) -> Data {
            let hex = uuid.uuidString.lowercased().replacingOccurrences(of: "-", with: "")
            var bytes = Data()
            var index = hex.startIndex
            while index < hex.endIndex {
                let next = hex.index(index, offsetBy: 2)
                bytes.append(UInt8(hex[index..<next], radix: 16)!)
                index = next
            }
            return bytes
        }
    }

    enum HandshakeFrame {
        static func encode<T: Encodable>(_ message: T) throws -> Data {
            let body = try CanonicalJSON.encode(message)
            guard !body.isEmpty, body.count <= maximumHandshakeBytes else { throw Error.invalidHandshake }
            var result = UInt32(body.count).bigEndianBytes
            result.append(body)
            return result
        }

        static func decodeHelloAck(_ frame: Data) throws -> HelloAck {
            guard frame.count >= 5 else { throw Error.invalidHandshake }
            let length = Int(UInt32(bigEndianBytes: frame.prefix(4)))
            guard length > 0, length <= maximumHandshakeBytes, frame.count == length + 4,
                  let object = try? JSONSerialization.jsonObject(with: frame.dropFirst(4)) as? [String: Any],
                  Set(object.keys) == Set(["type", "protocolVersion", "sessionID", "qrSHA256", "phoneNonce", "tvNonce", "tvPublicKey"])
            else { throw Error.invalidHandshake }
            let body = Data(frame.dropFirst(4))
            guard try CanonicalJSON.encode(JSONDecoder().decode(HelloAck.self, from: body)) == body else { throw Error.nonCanonicalJSON }
            return try JSONDecoder().decode(HelloAck.self, from: body)
        }
    }

    struct Frame: Equatable, Sendable {
        let header: FrameHeader
        let plaintext: Data

        func encode(using key: SymmetricKey, nonceRegistry: inout NonceRegistry) throws -> Data {
            guard header.sequence > 0, plaintext.count <= KyroDirectSyncProtocolV1.maximumFramePlaintextBytes else { throw Error.invalidFrame }
            let sealed = try AES.GCM.seal(plaintext, using: key, authenticating: header.aad)
            guard let combined = sealed.combined, combined.count >= 28 else { throw Error.invalidFrame }
            let nonceBytes = sealed.nonce.withUnsafeBytes { Data($0) }
            try nonceRegistry.register(nonceBytes)
            var body = header.aad
            body.append(combined)
            guard body.count <= 16_440 else { throw Error.invalidFrame }
            var result = UInt32(body.count).bigEndianBytes
            result.append(body)
            return result
        }

        static func decode(_ bytes: Data, expectedSessionID: UUID, expectedDirection: Direction,
                           using key: SymmetricKey, nonceRegistry: inout NonceRegistry) throws -> Frame {
            guard bytes.count >= 4 + 28 + 12 + 16, bytes.count <= 16_444 else { throw Error.invalidFrame }
            let bodyLength = Int(UInt32(bigEndianBytes: bytes.prefix(4)))
            guard bodyLength == bytes.count - 4, bodyLength >= 56 else { throw Error.invalidFrame }
            let body = Data(bytes.dropFirst(4))
            guard body[0] == 0, body[1] == UInt8(protocolVersion) else { throw Error.invalidFrame }
            let uuidBytes = Data(body[2..<18])
            let directionByte = body[18]
            let sequence = UInt64(bigEndianBytes: body[19..<27])
            let typeByte = body[27]
            guard let direction = Direction(rawValue: directionByte), direction == expectedDirection,
                  let type = FrameType(rawValue: typeByte), sequence > 0,
                  let sessionID = UUID(networkBytes: uuidBytes), sessionID == expectedSessionID
            else { throw directionByte == expectedDirection.rawValue ? Error.invalidFrame : Error.wrongDirection }
            let aad = Data(body.prefix(28))
            let combined = Data(body.dropFirst(28))
            let sealed: AES.GCM.SealedBox
            do { sealed = try AES.GCM.SealedBox(combined: combined) }
            catch { throw Error.invalidFrame }
            try nonceRegistry.register(sealed.nonce.withUnsafeBytes { Data($0) })
            let plaintext: Data
            do { plaintext = try AES.GCM.open(sealed, using: key, authenticating: aad) }
            catch { throw Error.invalidFrame }
            guard plaintext.count <= maximumFramePlaintextBytes else { throw Error.invalidFrame }
            return Frame(header: FrameHeader(sessionID: sessionID, direction: direction, sequence: sequence, type: type), plaintext: plaintext)
        }
    }

    struct ReceiveSequence: Sendable {
        private(set) var next: UInt64 = 1
        private(set) var exhausted = false

        mutating func accept(_ sequence: UInt64) throws {
            guard !exhausted, sequence == next else { throw Error.sequenceViolation }
            if next == UInt64.max { exhausted = true } else { next += 1 }
        }
    }

    struct SnapshotChunkAssembler {
        let byteCount: Int
        let chunkCount: Int
        let digestHex: String
        private(set) var nextChunk = 0
        private(set) var bytes = Data()

        init(byteCount: Int, chunkCount: Int, digestHex: String) throws {
            guard (1...maximumPayloadBytes).contains(byteCount),
                  (1...maximumChunkCount).contains(chunkCount),
                  chunkCount == (byteCount + maximumChunkDataBytes - 1) / maximumChunkDataBytes,
                  digestHex.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil
            else { throw Error.invalidChunk }
            self.byteCount = byteCount
            self.chunkCount = chunkCount
            self.digestHex = digestHex
            bytes.reserveCapacity(byteCount)
        }

        var isComplete: Bool { nextChunk == chunkCount && bytes.count == byteCount }

        mutating func append(_ plaintext: Data) throws -> Data? {
            guard !isComplete, plaintext.count > 6 else { throw Error.invalidChunk }
            let index = Int(UInt16(bigEndianBytes: plaintext.prefix(2)))
            let offset = Int(UInt32(bigEndianBytes: plaintext[2..<6]))
            let chunk = Data(plaintext.dropFirst(6))
            let expectedOffset = nextChunk * maximumChunkDataBytes
            let expectedLength = min(maximumChunkDataBytes, byteCount - expectedOffset)
            guard index == nextChunk, offset == expectedOffset, chunk.count == expectedLength,
                  chunk.count <= maximumChunkDataBytes,
                  bytes.count + chunk.count <= byteCount
            else { throw Error.invalidChunk }
            bytes.append(chunk)
            nextChunk += 1
            guard isComplete else { return nil }
            guard CanonicalJSON.sha256Hex(bytes) == digestHex else { throw Error.digestMismatch }
            return bytes
        }
    }
}

private enum CanonicalJSON {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

private extension UInt32 {
    var bigEndianBytes: Data { withUnsafeBytes(of: bigEndian, Data.init) }
    init(bigEndianBytes bytes: some Collection<UInt8>) {
        self = bytes.reduce(0) { ($0 << 8) | UInt32($1) }
    }
}

private extension UInt16 {
    init(bigEndianBytes bytes: some Collection<UInt8>) {
        self = bytes.reduce(0) { ($0 << 8) | UInt16($1) }
    }
}

private extension UInt64 {
    var bigEndianBytes: Data { withUnsafeBytes(of: bigEndian, Data.init) }
    init(bigEndianBytes bytes: some Collection<UInt8>) {
        self = bytes.reduce(0) { ($0 << 8) | UInt64($1) }
    }
}

private extension UUID {
    init?(networkBytes: Data) {
        guard networkBytes.count == 16 else { return nil }
        let bytes = Array(networkBytes)
        self.init(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
#endif
