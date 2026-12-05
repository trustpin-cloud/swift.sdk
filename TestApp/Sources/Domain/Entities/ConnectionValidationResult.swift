import Foundation

/// The result of checking a server against the pinning policy: how the SDK
/// decided the connection, never the certificate itself.
struct ConnectionValidationResult: Sendable {
    let host: String
    let port: Int
    let isAccepted: Bool
    let matchedPin: String
    let caCoverage: String
}
