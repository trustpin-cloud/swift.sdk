import Foundation

struct ValidateConnectionUseCase: Sendable {
    let validationRepository: ConnectionValidationRepository
    let logRepository: LogRepository

    var isOffered: Bool { validationRepository.isOffered }

    /// Validates the connection to `host:port` and returns a one-line outcome
    /// for the screen; the details go to the log.
    func callAsFunction(host: String, port: Int) async -> String {
        logRepository.append("🔐 Validating the connection to: \(host):\(port)", level: .info)
        do {
            let result = try await validationRepository.validate(host: host, port: port)
            logRepository.append("✅ Server accepted by the pinning policy", level: .success)
            logRepository.append("📌 Matched pin: \(result.matchedPin), CA coverage: \(result.caCoverage)", level: .info)
            return "✅ \(host):\(port) accepted (pin: \(result.matchedPin))"
        } catch {
            logRepository.append("❌ Connection validation failed: \(error.localizedDescription)", level: .error)
            return "❌ \(host):\(port) rejected: \(error.localizedDescription)"
        }
    }
}
