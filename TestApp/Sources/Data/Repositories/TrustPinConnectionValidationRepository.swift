import Foundation
import TrustPinKit

/// Checks a server against the pinning policy with
/// `TrustPin.validateConnection(host:port:)`: the SDK connects to the host and
/// port, verifies the server and closes the connection without sending a
/// request.
///
/// `validateConnection` is offered on iOS, iPadOS and macOS (Mac Catalyst and
/// iPhone and iPad apps on Apple Vision Pro included), not on tvOS, watchOS or
/// in native visionOS apps; there the sample hides the check.
final actor TrustPinConnectionValidationRepository: ConnectionValidationRepository {
    nonisolated var isOffered: Bool {
        #if os(iOS) || os(macOS)
        true
        #else
        false
        #endif
    }

    func validate(host: String, port: Int) async throws -> ConnectionValidationResult {
        #if os(iOS) || os(macOS)
        let outcome = try await TrustPin.validateConnection(host: host, port: port)
        return ConnectionValidationResult(
            host: host,
            port: port,
            isAccepted: outcome.isAccepted,
            matchedPin: String(describing: outcome.matchedPin),
            caCoverage: String(describing: outcome.caCoverage)
        )
        #else
        throw ConnectionValidationUnavailable()
        #endif
    }
}

/// Thrown where `validateConnection` is not offered (the sample hides the
/// check there, so this is never reached from the UI).
struct ConnectionValidationUnavailable: LocalizedError {
    var errorDescription: String? { "validateConnection is not offered on this platform" }
}
