import Foundation
@testable import Kyro

extension AccountSignInModel.Operations {
    /// Maps a stubbed wire client through SiloDomainMapping for AccountSignIn tests.
    static func stubbed(_ api: APIv2Client) -> AccountSignInModel.Operations {
        AccountSignInModel.Operations(
            authProviders: { url in
                guard let wire = try? await api.authProviders(serverURL: url) else { return nil }
                return wire.items.map(SiloDomainMapping.authProvider(from:))
            },
            oauthCapabilities: { url in
                guard let wire = try? await api.oauthCapabilities(serverURL: url) else { return nil }
                return SiloDomainMapping.oauthCapabilities(from: wire)
            },
            externalSignInCapabilities: { account in
                SiloDomainMapping.externalSignInCapabilities(
                    from: try await api.externalSignInCapabilities(expectedAccount: account)
                )
            },
            accountIdentities: { account in
                SiloDomainMapping.accountIdentities(
                    from: try await api.accountIdentities(expectedAccount: account)
                )
            },
            linkIdentityWithCredentials: { installationId, password, username, directoryPassword, account in
                SiloDomainMapping.accountIdentity(
                    from: try await api.linkIdentityWithCredentials(
                        installationId: installationId,
                        password: password,
                        username: username,
                        directoryPassword: directoryPassword,
                        expectedAccount: account
                    )
                )
            },
            linkIdentityWithNetwork: { installationId, password, account in
                SiloDomainMapping.accountIdentity(
                    from: try await api.linkIdentityWithNetwork(
                        installationId: installationId,
                        password: password,
                        expectedAccount: account
                    )
                )
            },
            deleteAccountIdentity: { id, account in
                try await api.deleteAccountIdentity(id: id, expectedAccount: account)
            }
        )
    }
}
