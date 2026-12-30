import Foundation

enum SiloLegalLinks {
    static let privacyPolicy = URL(string: "https://siloserver.org/privacy")!
    static let repository = URL(string: "https://github.com/Silo-Server/silo-apple")!

    /// The published source archive for this build. Release lanes stamp it as
    /// `KyroSourceURL` (legacy key `SiloSourceURL`); local builds have none
    /// and link the repository.
    static let sourceCode: URL = {
        let bundle = Bundle.main
        let stamped = bundle.object(forInfoDictionaryKey: "KyroSourceURL") as? String
            ?? bundle.object(forInfoDictionaryKey: "SiloSourceURL") as? String
        #if os(iOS) && KYRO_ROOMS_EXPERIMENTAL
        return sourceURL(stamped: stamped,
                         kyroVersion: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                         kyroBuild: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        #else
        return sourceURL(stamped: stamped)
        #endif
    }()

    /// Accepts the upstream release archive or a build-specific Kyro source offer.
    static func sourceURL(stamped: String?, kyroVersion: String? = nil, kyroBuild: String? = nil) -> URL {
        guard let stamped,
              let url = URL(string: stamped),
              url.scheme == "https",
              url.host == repository.host else {
            return repository
        }
        if url.path.hasPrefix(repository.path + "/releases/download/") { return url }

        // A reviewed Kyro source offer is a different release asset. Bind
        // the exact filename and tag to the version/build of this iOS binary.
        guard let kyroVersion, let kyroBuild,
              kyroVersion.range(of: #"\A[0-9]+\.[0-9]+\.[0-9]+\z"#, options: .regularExpression) != nil,
              kyroBuild.range(of: #"\A[0-9]+\z"#, options: .regularExpression) != nil,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil, parts.fragment == nil else { return repository }
        let tag = "kyro-x-ios-v\(kyroVersion)-build\(kyroBuild)"
        let asset = "Kyro-X-iOS-v\(kyroVersion)-Build\(kyroBuild)-Source.tar.gz"
        let expectedPath = "/jmargocubs/feather-apps/releases/download/\(tag)/\(asset)"
        return parts.percentEncodedPath == expectedPath ? url : repository
    }
}
