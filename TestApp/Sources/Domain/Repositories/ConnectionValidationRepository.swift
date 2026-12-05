import Foundation

protocol ConnectionValidationRepository: Sendable {
    /// Whether the platform offers the check (`validateConnection` exists on
    /// iOS, iPadOS and macOS only).
    var isOffered: Bool { get }

    /// Connects to `host:port`, verifies the server against the pinning policy
    /// and closes the connection without sending a request.
    func validate(host: String, port: Int) async throws -> ConnectionValidationResult
}
