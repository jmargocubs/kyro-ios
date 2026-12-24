#if os(iOS)
import AVFoundation
import CryptoKit
import Network
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class KyroDirectSyncPairingModel {
    enum State: Equatable {
        case idle
        case requestingCamera
        case scanning
        case discovering
        case connecting
        case comparingCode(String)
        case confirming
        case authenticated
        case failed(String)
    }

    private(set) var state: State = .idle
    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var qr: KyroDirectSyncProtocolV1.QRPayload?
    private var qrBytes: Data?
    private var scanStartedAt: ContinuousClock.Instant?
    private var phonePrivateKey: Curve25519.KeyAgreement.PrivateKey?
    private var keys: KyroDirectSyncCryptoPrimitives.SessionKeys?
    private var transcriptHash: String?
    private var cameraRequestID = UUID()
    private var handshakeStarted = false
    private var phoneSequence: UInt64 = 1
    private var televisionSequence = KyroDirectSyncProtocolV1.ReceiveSequence()
    private var phoneNonces = KyroDirectSyncProtocolV1.NonceRegistry()
    private var televisionNonces = KyroDirectSyncProtocolV1.NonceRegistry()

    var isScanning: Bool { state == .scanning }

    func beginScan() {
        guard state == .idle || isRetryable else { return }
        resetSession()
        state = .requestingCamera
        let requestID = cameraRequestID
        Task {
            let allowed: Bool
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: allowed = true
            case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
            default: allowed = false
            }
            guard self.cameraRequestID == requestID, self.state == .requestingCamera else { return }
            state = allowed ? .scanning : .failed("Camera access is needed to scan the Apple TV pairing code. You can enable it in Settings.")
        }
    }

    func didScan(_ bytes: Data) {
        guard state == .scanning else { return }
        do {
            let now = UInt64(Date().timeIntervalSince1970)
            let qr = try KyroDirectSyncProtocolV1.QRPayload.decode(bytes, nowUnixSeconds: now)
            self.qr = qr
            qrBytes = bytes
            let sessionStart = ContinuousClock.now
            scanStartedAt = sessionStart
            state = .discovering
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(120))
                guard let self, self.scanStartedAt == sessionStart,
                      self.state != .authenticated, self.state != .idle
                else { return }
                self.fail("The Apple TV pairing session expired. Ask it to show a new code.")
            }
            discover(qr)
        } catch {
            state = .failed(error is KyroDirectSyncProtocolV1.Error ? "That code is invalid or expired. Ask Apple TV to show a new pairing code." : "The pairing code could not be read.")
        }
    }

    func confirmCode() {
        guard case .comparingCode = state, let qr, let keys,
              let connection, isSessionFresh(qr) else {
            fail("The pairing session expired. Start again from Apple TV.")
            return
        }
        state = .confirming
        Task {
            do {
                guard let transcriptHash else { throw KyroDirectSyncProtocolV1.Error.invalidHandshake }
                let confirmation = SASConfirmation(decision: "confirmed", transcriptSHA256: transcriptHash)
                let plaintext = try Self.canonical(confirmation)
                let frame = KyroDirectSyncProtocolV1.Frame(
                    header: .init(sessionID: qr.sessionUUID, direction: .phoneToTelevision,
                                  sequence: phoneSequence, type: .sasConfirm), plaintext: plaintext)
                phoneSequence += 1
                try await Self.send(frame.encode(using: keys.phoneToTelevision, nonceRegistry: &phoneNonces), on: connection)

                let received = try await Self.receiveFrame(on: connection)
                let peerFrame = try KyroDirectSyncProtocolV1.Frame.decode(
                    received, expectedSessionID: qr.sessionUUID,
                    expectedDirection: .televisionToPhone, using: keys.televisionToPhone,
                    nonceRegistry: &televisionNonces)
                try televisionSequence.accept(peerFrame.header.sequence)
                guard peerFrame.header.type == .sasConfirm,
                      try Self.isValidConfirmation(peerFrame.plaintext, expectedHash: transcriptHash)
                else { throw KyroDirectSyncProtocolV1.Error.invalidHandshake }
                guard isSessionFresh(qr), state == .confirming else {
                    throw KyroDirectSyncProtocolV1.Error.expired
                }
                state = .authenticated
                connection.cancel()
                self.connection = nil
                phonePrivateKey = nil
                self.keys = nil
                self.transcriptHash = nil
            } catch {
                fail("Pairing could not be authenticated. Cancelled without transferring data.")
            }
        }
    }

    func cancel() {
        resetSession()
        state = .idle
    }

    private func resetSession() {
        browser?.cancel()
        browser = nil
        connection?.cancel()
        connection = nil
        qr = nil
        qrBytes = nil
        phonePrivateKey = nil
        keys = nil
        transcriptHash = nil
        scanStartedAt = nil
        phoneSequence = 1
        televisionSequence = KyroDirectSyncProtocolV1.ReceiveSequence()
        phoneNonces = KyroDirectSyncProtocolV1.NonceRegistry()
        televisionNonces = KyroDirectSyncProtocolV1.NonceRegistry()
        cameraRequestID = UUID()
        handshakeStarted = false
    }

    private var isRetryable: Bool {
        if case .failed = state { return true }
        return false
    }

    private func discover(_ qr: KyroDirectSyncProtocolV1.QRPayload) {
        let browser = NWBrowser(for: .bonjour(type: qr.serviceType, domain: nil), using: .tcp)
        self.browser = browser
        browser.stateUpdateHandler = { [weak self] state in
            guard case .failed = state else { return }
            Task { @MainActor in self?.fail("Apple TV could not be found on this local network. Check both devices are on the same Wi-Fi and try again.") }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let result = results.first(where: { result in
                guard case let .service(name, type, _, _) = result.endpoint else { return false }
                return name == qr.serviceInstance && type == qr.serviceType
            }) else { return }
            Task { @MainActor in self?.connect(to: result.endpoint, qr: qr) }
        }
        browser.start(queue: .main)
    }

    private func connect(to endpoint: NWEndpoint, qr: KyroDirectSyncProtocolV1.QRPayload) {
        guard state == .discovering, isSessionFresh(qr) else {
            fail("The Apple TV pairing code expired. Ask it to show a new code.")
            return
        }
        browser?.cancel()
        browser = nil
        state = .connecting
        let connection = NWConnection(to: endpoint, using: .tcp)
        self.connection = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard state == .ready, let connection else {
                if case .failed = state {
                    Task { @MainActor in self?.fail("The local Apple TV connection failed. No data was transferred.") }
                }
                return
            }
            Task { @MainActor in await self?.performHandshake(on: connection, qr: qr) }
        }
        connection.start(queue: .main)
    }

    private func performHandshake(on connection: NWConnection, qr: KyroDirectSyncProtocolV1.QRPayload) async {
        guard !handshakeStarted, state == .connecting,
              let qrBytes, isSessionFresh(qr) else { fail("The pairing session expired."); return }
        handshakeStarted = true
        let phonePrivateKey = KyroDirectSyncCryptoPrimitives.makeEphemeralKey()
        let phoneNonce = Data((0..<32).map { _ in UInt8.random(in: .min ... .max) })
        self.phonePrivateKey = phonePrivateKey
        do {
            let hello = KyroDirectSyncProtocolV1.Hello(qr: qr, canonicalQR: qrBytes,
                                                       phoneNonce: phoneNonce,
                                                       phonePublicKey: phonePrivateKey.publicKey.rawRepresentation)
            try await Self.send(hello.framed(), on: connection)
            let response = try await Self.receiveHandshake(on: connection)
            guard isSessionFresh(qr), state == .connecting else {
                throw KyroDirectSyncProtocolV1.Error.expired
            }
            let ack = try KyroDirectSyncProtocolV1.HandshakeFrame.decodeHelloAck(response)
            let (televisionNonce, televisionPublicKey) = try ack.validate(qr: qr, qrBytes: qrBytes,
                                                                          expectedPhoneNonce: phoneNonce)
            let transcript = try KyroDirectSyncCryptoPrimitives.Transcript(
                sessionID: qr.sessionUUID, canonicalQRBytes: qrBytes,
                televisionNonce: televisionNonce, phoneNonce: phoneNonce,
                televisionPublicKey: televisionPublicKey,
                phonePublicKey: phonePrivateKey.publicKey.rawRepresentation)
            let derived = try KyroDirectSyncCryptoPrimitives.deriveSessionKeys(
                localPrivateKey: phonePrivateKey, peerPublicKeyBytes: televisionPublicKey,
                role: .phone, transcript: transcript)
            keys = derived
            transcriptHash = Self.sha256Hex(transcript.bindingBytes)
            state = .comparingCode(derived.shortAuthenticationString)
        } catch {
            fail("The Apple TV pairing handshake was invalid or could not be completed.")
        }
    }

    private func isSessionFresh(_ qr: KyroDirectSyncProtocolV1.QRPayload) -> Bool {
        guard let scanStartedAt else { return false }
        let wallClockValid = UInt64(Date().timeIntervalSince1970) <= qr.expiresAtUnixSeconds
        return wallClockValid && ContinuousClock.now - scanStartedAt < .seconds(120)
    }

    private func fail(_ message: String) {
        browser?.cancel()
        browser = nil
        connection?.cancel()
        connection = nil
        phonePrivateKey = nil
        keys = nil
        transcriptHash = nil
        qr = nil
        qrBytes = nil
        scanStartedAt = nil
        if state != .idle { state = .failed(message) }
    }

    private static func isValidConfirmation(_ bytes: Data, expectedHash: String) throws -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              Set(object.keys) == Set(["decision", "transcriptSHA256"]),
              let confirmation = try? JSONDecoder().decode(SASConfirmation.self, from: bytes),
              try canonical(confirmation) == bytes
        else { return false }
        return confirmation.decision == "confirmed" && confirmation.transcriptSHA256 == expectedHash
    }

    private static func send(_ data: Data, on connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Swift.Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            })
        }
    }

    private static func receiveExactly(_ count: Int, on connection: NWConnection) async throws -> Data {
        guard count > 0 else { return Data() }
        var received = Data()
        while received.count < count {
            let remaining = count - received.count
            let part: Data = try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { data, _, complete, error in
                    if let error { continuation.resume(throwing: error) }
                    else if let data, !data.isEmpty { continuation.resume(returning: data) }
                    else if complete { continuation.resume(throwing: KyroDirectSyncProtocolV1.Error.invalidFrame) }
                    else { continuation.resume(throwing: KyroDirectSyncProtocolV1.Error.invalidFrame) }
                }
            }
            guard part.count <= remaining else { throw KyroDirectSyncProtocolV1.Error.invalidFrame }
            received.append(part)
        }
        return received
    }

    private static func receiveHandshake(on connection: NWConnection) async throws -> Data {
        let prefix = try await receiveExactly(4, on: connection)
        let length = Int(UInt32(bigEndianBytes: prefix))
        guard (1...KyroDirectSyncProtocolV1.maximumHandshakeBytes).contains(length) else {
            throw KyroDirectSyncProtocolV1.Error.invalidHandshake
        }
        var frame = prefix
        frame.append(try await receiveExactly(length, on: connection))
        return frame
    }

    private static func receiveFrame(on connection: NWConnection) async throws -> Data {
        let prefix = try await receiveExactly(4, on: connection)
        let length = Int(UInt32(bigEndianBytes: prefix))
        guard (56...16_440).contains(length) else { throw KyroDirectSyncProtocolV1.Error.invalidFrame }
        var frame = prefix
        frame.append(try await receiveExactly(length, on: connection))
        return frame
    }

    private static func canonical<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private struct SASConfirmation: Codable {
        let decision: String
        let transcriptSHA256: String
    }
}

struct KyroDirectSyncPairingView: View {
    @State private var model = KyroDirectSyncPairingModel()

    var body: some View {
        List {
            Section {
                Label("Secure pairing only", systemImage: "lock.shield")
                    .foregroundStyle(Color.siloOnSurface)
                Text("This verifies that your iPhone and Apple TV share the same short code over an encrypted local connection. No account data or credentials are sent yet; snapshot transfer is not enabled in this build.")
                    .font(.footnote)
                    .foregroundStyle(Color.siloSecondaryText)
            }
            .listRowBackground(Color.siloGroupedCell)

            if model.isScanning {
                Section("Scan the code shown on Apple TV") {
                    KyroDirectSyncQRScanner { model.didScan($0) }
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel("Apple TV Direct Sync QR scanner")
                }
                .listRowBackground(Color.siloGroupedCell)
            }

            Section("Pairing status") {
                switch model.state {
                case .idle:
                    Text("Ready to scan an Apple TV pairing code.")
                case .requestingCamera:
                    ProgressView("Checking camera access…")
                case .scanning:
                    Text("Point the camera at the code on Apple TV.")
                case .discovering:
                    ProgressView("Finding the named Apple TV service on your local network…")
                case .connecting:
                    ProgressView("Establishing an encrypted connection…")
                case .comparingCode(let code):
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Compare this code with the one on Apple TV")
                        Text(code).font(.largeTitle.monospacedDigit().weight(.bold)).accessibilityLabel("Security code \(code)")
                        Button("I verified the code") { model.confirmCode() }
                            .buttonStyle(.borderedProminent)
                    }
                case .confirming:
                    ProgressView("Waiting for Apple TV to confirm the same code…")
                case .authenticated:
                    Label("Both devices confirmed the encrypted pairing.", systemImage: "checkmark.shield.fill")
                        .foregroundStyle(.green)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            .listRowBackground(Color.siloGroupedCell)

            Section {
                if model.state == .idle || isFailed {
                    Button { model.beginScan() } label: {
                        Label("Scan Apple TV pairing code", systemImage: "qrcode.viewfinder")
                    }
                    .disabled(model.state == .requestingCamera)
                }
                if model.state != .idle {
                    Button("Cancel", role: .cancel) { model.cancel() }
                }
            }
            .listRowBackground(Color.siloGroupedCell)
        }
        .settingsListChrome()
        .navigationTitle("Direct Sync")
        .siloNavigationTitleDisplayMode(.inline)
        .siloToolbarColorSchemeDark()
        .onDisappear { model.cancel() }
    }

    private var isFailed: Bool {
        if case .failed = model.state { return true }
        return false
    }
}

private struct KyroDirectSyncQRScanner: UIViewControllerRepresentable {
    let onCode: (Data) -> Void

    func makeUIViewController(context: Context) -> ScannerController {
        let controller = ScannerController()
        controller.onCode = onCode
        return controller
    }

    func updateUIViewController(_ controller: ScannerController, context: Context) {
        controller.onCode = onCode
    }

    final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCode: ((Data) -> Void)?
        private let session = AVCaptureSession()
        private let sessionQueue = DispatchQueue(label: "com.cubbiestream.kyro.direct-sync.camera", qos: .userInitiated)
        private var previewLayer: AVCaptureVideoPreviewLayer?
        private var configured = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            configureSession()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            previewLayer?.frame = view.bounds
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            if configured { sessionQueue.async { [session] in if !session.isRunning { session.startRunning() } } }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            sessionQueue.async { [session] in if session.isRunning { session.stopRunning() } }
        }

        private func configureSession() {
            guard !configured,
                  let camera = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: camera),
                  session.canAddInput(input) else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            view.layer.addSublayer(layer)
            previewLayer = layer
            configured = true
            sessionQueue.async { [session] in session.startRunning() }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput,
                            didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard let value = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  value.type == .qr, let text = value.stringValue,
                  let data = text.data(using: .utf8) else { return }
            sessionQueue.async { [session] in if session.isRunning { session.stopRunning() } }
            onCode?(data)
        }
    }
}

private extension UInt32 {
    init(bigEndianBytes bytes: Data) { self = bytes.reduce(0) { ($0 << 8) | UInt32($1) } }
}
#endif
