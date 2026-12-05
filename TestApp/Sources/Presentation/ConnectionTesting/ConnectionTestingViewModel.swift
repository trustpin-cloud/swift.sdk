import Combine
import Foundation

@MainActor
final class ConnectionTestingViewModel: ObservableObject {
    @Published var testURL: String
    @Published private(set) var isTesting = false
    @Published private(set) var statusMessage = "TrustPin not configured"
    /// One line with the outcome of the last connection validation.
    @Published private(set) var validationOutcome: String?

    private let testConnection: TestPinnedConnectionUseCase
    private let validateConnection: ValidateConnectionUseCase
    private let clearLogs: ClearLogsUseCase
    private let logRepository: LogRepository
    private let session: PinningSession
    private var cancellables = Set<AnyCancellable>()

    init(
        testConnection: TestPinnedConnectionUseCase,
        validateConnection: ValidateConnectionUseCase,
        clearLogs: ClearLogsUseCase,
        logRepository: LogRepository,
        session: PinningSession,
        // The sample project pins cdn.trustpin.cloud (and the attestation API host);
        // the default test URL must be a pinned host or strict mode rejects it.
        initialTestURL: String = "" // trustpin:sample-credential
    ) {
        self.testConnection = testConnection
        self.validateConnection = validateConnection
        self.clearLogs = clearLogs
        self.logRepository = logRepository
        self.session = session
        self.testURL = initialTestURL

        session.$isConfigured
            .map { $0 ? "TrustPin configured" : "TrustPin not configured" }
            .assign(to: \.statusMessage, on: self)
            .store(in: &cancellables)
    }

    var isConfigured: Bool { session.isConfigured }

    var trimmedURL: String {
        testURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isURLEmpty: Bool { trimmedURL.isEmpty }

    /// `validateConnection` is offered on iOS, iPadOS and macOS only.
    var isValidationOffered: Bool { validateConnection.isOffered }

    func runConnectionTest() {
        guard session.isConfigured else {
            logRepository.append("Test connection failed: TrustPin not configured", level: .warning)
            return
        }
        guard !isURLEmpty else {
            logRepository.append("Test connection failed: No URL provided", level: .warning)
            return
        }
        guard let url = URL(string: trimmedURL) else {
            logRepository.append("Test connection failed: Invalid URL", level: .error)
            return
        }

        Task { @MainActor in
            isTesting = true
            statusMessage = "Testing connection..."
            _ = await testConnection(url: url)
            isTesting = false
            statusMessage = session.isConfigured ? "TrustPin configured" : "TrustPin not configured"
        }
    }

    func runValidateConnection() {
        guard isValidationOffered else { return }
        guard !isURLEmpty else {
            logRepository.append("Connection validation failed: No URL provided", level: .warning)
            return
        }
        guard let url = URL(string: trimmedURL), let host = url.host else {
            logRepository.append("Connection validation failed: Invalid URL format", level: .error)
            return
        }
        let port = url.port ?? 443

        Task { @MainActor in
            isTesting = true
            statusMessage = "Validating the connection..."
            validationOutcome = await validateConnection(host: host, port: port)
            isTesting = false
            statusMessage = session.isConfigured ? "TrustPin configured" : "TrustPin not configured"
        }
    }

    func clearLog() {
        clearLogs()
    }
}
