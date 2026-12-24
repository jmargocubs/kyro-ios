#if KYRO_STANDALONE_TESTS
import CryptoKit
import Foundation

enum KyroDirectSyncProtocolHostChecks {
    static func run() throws {
        let nonce = Data(repeating: 0x33, count: 32)
        let publicKey = Data(repeating: 0x44, count: 32)
        let qr = try makeQR(nonce: nonce, publicKey: publicKey, expires: 220)
        let qrBytes = try canonical(qr)
        let parsed = try KyroDirectSyncProtocolV1.QRPayload.decode(qrBytes, nowUnixSeconds: 100)
        try expect(parsed.sessionID == qr.sessionID && parsed.nonceBytes == nonce, "canonical QR fields decode")
        try expect(parsed.publicKeyBytes == publicKey, "QR public key base64url decoding")
        try expectThrows("expired QR rejected") {
            _ = try KyroDirectSyncProtocolV1.QRPayload.decode(qrBytes, nowUnixSeconds: 221)
        }
        try expectThrows("noncanonical QR JSON rejected") {
            _ = try KyroDirectSyncProtocolV1.QRPayload.decode(Data((String(decoding: qrBytes, as: UTF8.self) + " ").utf8), nowUnixSeconds: 100)
        }
        try expectThrows("unknown QR field rejected") {
            var object = try JSONSerialization.jsonObject(with: qrBytes) as! [String: Any]
            object["secret"] = "never-allowed"
            let bytes = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
            _ = try KyroDirectSyncProtocolV1.QRPayload.decode(bytes, nowUnixSeconds: 100)
        }

        let phoneKey = KyroDirectSyncCryptoPrimitives.makeEphemeralKey()
        let hello = KyroDirectSyncProtocolV1.Hello(qr: parsed, canonicalQR: qrBytes,
                                                   phoneNonce: nonce,
                                                   phonePublicKey: phoneKey.publicKey.rawRepresentation)
        let helloFrame = try hello.framed()
        let helloBodyLength = Int(UInt32(bigEndianBytes: helloFrame.prefix(4)))
        try expect(helloBodyLength == helloFrame.count - 4 && helloBodyLength <= 1_024,
                   "hello uses bounded four-byte length prefix")

        let televisionKey = KyroDirectSyncCryptoPrimitives.makeEphemeralKey()
        let ack = KyroDirectSyncProtocolV1.HelloAck(type: "hello-ack", protocolVersion: 1,
                                                    sessionID: parsed.sessionID,
                                                    qrSHA256: sha(qrBytes),
                                                    phoneNonce: KyroDirectSyncProtocolV1.QRPayload.base64URL(nonce),
                                                    tvNonce: KyroDirectSyncProtocolV1.QRPayload.base64URL(Data(repeating: 0x55, count: 32)),
                                                    tvPublicKey: KyroDirectSyncProtocolV1.QRPayload.base64URL(publicKey))
        let ackBytes = try canonical(ack)
        var lengthPrefixedAck = UInt32(ackBytes.count).bigEndianBytes
        lengthPrefixedAck.append(ackBytes)
        let decodedAck = try KyroDirectSyncProtocolV1.HandshakeFrame.decodeHelloAck(lengthPrefixedAck)
        let (tvNonce, tvPublicKey) = try decodedAck.validate(qr: parsed, qrBytes: qrBytes, expectedPhoneNonce: nonce)
        try expect(tvNonce == Data(repeating: 0x55, count: 32) && tvPublicKey == publicKey,
                   "hello-ack binds echoed phone nonce and QR TV key")
        try expect(televisionKey.publicKey.rawRepresentation.count == 32,
                   "ephemeral CryptoKit key representation is exactly 32 bytes")

        let fixedPhoneKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Data(repeating: 0x01, count: 32))
        let fixedTelevisionKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Data(repeating: 0x02, count: 32))
        let goldenQR = try makeQR(nonce: Data(repeating: 0x03, count: 32),
                                  publicKey: fixedTelevisionKey.publicKey.rawRepresentation, expires: 220)
        let goldenQRBytes = try canonical(goldenQR)
        let goldenTranscript = try KyroDirectSyncCryptoPrimitives.Transcript(
            sessionID: goldenQR.sessionUUID, canonicalQRBytes: goldenQRBytes,
            televisionNonce: Data(repeating: 0x04, count: 32), phoneNonce: Data(repeating: 0x05, count: 32),
            televisionPublicKey: fixedTelevisionKey.publicKey.rawRepresentation,
            phonePublicKey: fixedPhoneKey.publicKey.rawRepresentation)
        let goldenKeys = try KyroDirectSyncCryptoPrimitives.deriveSessionKeys(
            localPrivateKey: fixedPhoneKey,
            peerPublicKeyBytes: fixedTelevisionKey.publicKey.rawRepresentation,
            role: .phone, transcript: goldenTranscript)
        try expect(goldenKeys.shortAuthenticationString == "019257"
                   && sha(keyBytes(goldenKeys.phoneToTelevision)) == "81d610cc2df71f650e9462d6e9340d65a64f505c8de86e91c90d3ccd2edcedd8"
                   && sha(keyBytes(goldenKeys.televisionToPhone)) == "1d58f2fae120840925aea3b8e82967b8947eab35386080652037def20e2f6e0e",
                   "fixed transcript produces agreed SAS and directional-key fingerprints")

        let session = UUID(uuidString: parsed.sessionID)!
        let header = KyroDirectSyncProtocolV1.FrameHeader(sessionID: session, direction: .phoneToTelevision,
                                                          sequence: 1, type: .sasConfirm)
        try expect(Array(header.aad.prefix(18)) == [0, 1] + Array(UUIDBytes(session)),
                   "AAD uses version 1 and RFC/network UUID bytes")
        try expect(header.aad[18] == 0, "iOS-to-tvOS direction is byte zero")
        let symmetricKey = SymmetricKey(size: .bits256)
        let frame = KyroDirectSyncProtocolV1.Frame(header: header, plaintext: Data("confirm".utf8))
        var outgoingNonces = KyroDirectSyncProtocolV1.NonceRegistry()
        let wire = try frame.encode(using: symmetricKey, nonceRegistry: &outgoingNonces)
        var incomingNonces = KyroDirectSyncProtocolV1.NonceRegistry()
        let opened = try KyroDirectSyncProtocolV1.Frame.decode(wire, expectedSessionID: session,
                                                              expectedDirection: .phoneToTelevision,
                                                              using: symmetricKey, nonceRegistry: &incomingNonces)
        try expect(opened == frame, "AES-GCM frame round-trips with exact AAD")
        try expectThrows("wrong frame direction rejected") {
            var nonceRegistry = KyroDirectSyncProtocolV1.NonceRegistry()
            _ = try KyroDirectSyncProtocolV1.Frame.decode(wire, expectedSessionID: session,
                                                           expectedDirection: .televisionToPhone,
                                                           using: symmetricKey, nonceRegistry: &nonceRegistry)
        }
        try expectThrows("reused directional nonce rejected") {
            _ = try KyroDirectSyncProtocolV1.Frame.decode(wire, expectedSessionID: session,
                                                           expectedDirection: .phoneToTelevision,
                                                           using: symmetricKey, nonceRegistry: &incomingNonces)
        }
        var tampered = wire
        tampered[tampered.count - 1] ^= 1
        try expectThrows("altered authenticated frame rejected") {
            var nonceRegistry = KyroDirectSyncProtocolV1.NonceRegistry()
            _ = try KyroDirectSyncProtocolV1.Frame.decode(tampered, expectedSessionID: session,
                                                           expectedDirection: .phoneToTelevision,
                                                           using: symmetricKey, nonceRegistry: &nonceRegistry)
        }

        var sequence = KyroDirectSyncProtocolV1.ReceiveSequence()
        try sequence.accept(1)
        try expectThrows("replayed sequence rejected") { try sequence.accept(1) }
        try expectThrows("sequence gap rejected") { try sequence.accept(3) }

        let sample = Data((0..<17_000).map { UInt8($0 & 0xff) })
        var assembler = try KyroDirectSyncProtocolV1.SnapshotChunkAssembler(byteCount: sample.count,
                                                                             chunkCount: 2,
                                                                             digestHex: sha(sample))
        let first = try chunk(index: 0, offset: 0, data: Data(sample.prefix(16_378)))
        let final = try chunk(index: 1, offset: 16_378, data: Data(sample.dropFirst(16_378)))
        try expect(try assembler.append(first) == nil, "snapshot is incomplete before final chunk")
        try expect(try assembler.append(final) == sample, "advertised chunks and SHA-256 complete exact payload")
        try expectThrows("chunk after exact completion rejected") { _ = try assembler.append(final) }

        var badOffset = try KyroDirectSyncProtocolV1.SnapshotChunkAssembler(byteCount: sample.count,
                                                                             chunkCount: 2,
                                                                             digestHex: sha(sample))
        let wrong = try chunk(index: 0, offset: 1, data: Data(sample.prefix(16_378)))
        try expectThrows("incorrect chunk offset rejected") { _ = try badOffset.append(wrong) }
        print("KyroDirectSyncProtocolHostChecks: 21 checks passed")
    }

    private static func makeQR(nonce: Data, publicKey: Data, expires: UInt64) throws -> KyroDirectSyncProtocolV1.QRPayload {
        .init(protocolVersion: 1,
              sessionID: "11111111-2222-4333-8444-555555555555",
              sessionNonce: KyroDirectSyncProtocolV1.QRPayload.base64URL(nonce),
              serviceInstance: "Kyro TV",
              serviceType: "_kyrosync._tcp",
              expiresAtUnixSeconds: expires,
              tvPublicKey: KyroDirectSyncProtocolV1.QRPayload.base64URL(publicKey))
    }

    private static func chunk(index: UInt16, offset: UInt32, data: Data) throws -> Data {
        var result = index.bigEndianBytes
        result.append(offset.bigEndianBytes)
        result.append(data)
        return result
    }

    private static func canonical<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    private static func sha(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func keyBytes(_ key: SymmetricKey) -> Data { key.withUnsafeBytes { Data($0) } }

    private static func UUIDBytes(_ id: UUID) -> Data {
        Data(id.uuidString.lowercased().replacingOccurrences(of: "-", with: "").chunkedHexBytes)
    }

    private static func expect(_ value: @autoclosure () throws -> Bool, _ description: String) throws {
        guard try value() else { throw Failure.failed(description) }
    }

    private static func expectThrows(_ description: String, _ operation: () throws -> Void) throws {
        do { try operation(); throw Failure.failed(description) }
        catch is Failure { throw Failure.failed(description) }
        catch { }
    }

    enum Failure: Swift.Error { case failed(String) }
}

private extension String {
    var chunkedHexBytes: [UInt8] {
        stride(from: 0, to: count, by: 2).compactMap { index in
            let start = self.index(startIndex, offsetBy: index)
            let end = self.index(start, offsetBy: 2)
            return UInt8(self[start..<end], radix: 16)
        }
    }
}

private extension UInt16 { var bigEndianBytes: Data { withUnsafeBytes(of: bigEndian, Data.init) } }
private extension UInt32 {
    var bigEndianBytes: Data { withUnsafeBytes(of: bigEndian, Data.init) }
    init(bigEndianBytes bytes: some Collection<UInt8>) { self = bytes.reduce(0) { ($0 << 8) | UInt32($1) } }
}
#endif
