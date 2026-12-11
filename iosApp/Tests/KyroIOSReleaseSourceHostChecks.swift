#if KYRO_IOS_SOURCE_HOST_TESTS
import Foundation

@main enum KyroIOSReleaseSourceHostChecks {
    static func main() {
        let root = "https://github.com/jmargocubs/feather-apps/releases/download/"
        let exact = root + "kyro-x-ios-v1.0.166-build23/Kyro-X-iOS-v1.0.166-Build23-Source.tar.gz"
        func resolve(_ stamp: String) -> URL {
            SiloLegalLinks.sourceURL(stamped: stamp, kyroVersion: "1.0.166", kyroBuild: "23")
        }
        precondition(resolve(exact).absoluteString == exact)
        for bad in [exact + "?token=fixture", exact + "#fragment",
                    exact.replacingOccurrences(of: "github.com/", with: "someone@github.com/"),
                    exact.replacingOccurrences(of: "github.com/", with: "github.com:443/"),
                    exact.replacingOccurrences(of: "build23", with: "build22"),
                    exact.replacingOccurrences(of: "Build23", with: "Build22"),
                    exact.replacingOccurrences(of: "feather-apps", with: "kyro-ios"),
                    exact.replacingOccurrences(of: "ios-v", with: "tvos-v"),
                    exact.replacingOccurrences(of: "Source.tar.gz", with: "Unsigned.ipa")] {
            precondition(resolve(bad) == SiloLegalLinks.repository, bad)
        }
        precondition(SiloLegalLinks.sourceURL(stamped: exact) == SiloLegalLinks.repository)
        let upstream = "https://github.com/Silo-Server/silo-apple/releases/download/v1.4.0%2Bios/Silo-source-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.tar.gz"
        precondition(resolve(upstream).absoluteString == upstream)
        print("12 release source-link checks passed")
    }
}
#endif
