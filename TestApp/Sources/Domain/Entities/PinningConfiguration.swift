import Foundation

struct PinningConfiguration: Sendable {
    let organizationId: String
    let projectId: String
    /// The ES512 public key of the project: the member `es512` of the SDK's
    /// `publicKeys` map.
    let es512PublicKey: String
    let mode: PinningMode

    /// Default starting point used by the sample app on first launch.
    ///
    /// In the published `swift.sdk` repository these credentials are blanked out at
    /// release time (see the `trustpin:sample-credential` sed step in
    /// `.github/workflows/deploy-version.yml`) so the app cannot be run end-to-end
    /// against a project the user does not own. End users create a free project at
    /// https://app.trustpin.cloud and paste their own `organizationId`, `projectId`,
    /// and base64 ES512 public key into the configuration screen.
    static let empty = PinningConfiguration(
        organizationId: "", // trustpin:sample-credential
        projectId: "", // trustpin:sample-credential
        es512PublicKey: "", // trustpin:sample-credential
        mode: .strict
    )

    var sanitized: PinningConfiguration {
        PinningConfiguration(
            organizationId: organizationId.trimmingCharacters(in: .whitespacesAndNewlines),
            projectId: projectId.trimmingCharacters(in: .whitespacesAndNewlines),
            es512PublicKey: es512PublicKey.trimmingCharacters(in: .whitespacesAndNewlines),
            mode: mode
        )
    }

    var isValid: Bool {
        !organizationId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !projectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !es512PublicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
