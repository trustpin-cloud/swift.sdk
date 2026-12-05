import Alamofire
import Foundation
import Security
import TrustPinKit

/// Alamofire `ServerTrustEvaluating` adapter for TrustPinKit.
///
/// Wires TrustPin pinning into an Alamofire `Session` as a one-liner, so the
/// evaluation sequence cannot be assembled incorrectly:
///
/// ```swift
/// let session = Session(serverTrustManager: ServerTrustManager(evaluators: [
///     "api.example.com": TrustPinServerTrustEvaluating()
/// ]))
/// ```
///
/// The evaluator verifies the connection's trust object through
/// `TrustPin.verify(domain:serverTrust:timeout:)`, the
/// verification the SDK's own `URLSessionDelegate` applies: the server must be
/// trusted by the system, its certificate must be valid for the host, and it
/// must satisfy the pinning policy of the domain. The trust object's anchors
/// decide platform trust. The SDK evaluates the trust object at the current
/// time with the policies already set on it and a hostname policy for the
/// host added: every policy set on it must pass as well. Trust exceptions or
/// an evaluation date set on it are not used. The evaluation may change the
/// evaluation policies, trust exceptions and evaluation date of the trust
/// object; do not use it while the evaluation runs or after it times out. It
/// is built exclusively on public SDK API — this module contains no SDK internals.
///
/// ## Blocking behavior
///
/// `ServerTrustEvaluating.evaluate` is synchronous, so this adapter blocks
/// its calling thread (Alamofire's session delegate queue — never the Swift
/// cooperative pool) while the async verification runs. The wait is bounded
/// by the bridge itself: it parks for at most the SDK's clamped timeout plus
/// a small grace period, then throws `TrustPinErrors.timeout` —
/// so even a regression in the SDK's own timeout path can never wedge the
/// session delegate queue.
///
/// The first handshake after app launch may include the pinning-configuration
/// fetch inside that window. To keep handshakes fast, await readiness once at
/// startup:
///
/// ```swift
/// try await TrustPin.awaitConfiguration()
/// ```
///
/// ## Cleartext caveat
///
/// Plain `http://` requests never perform a TLS handshake and are never
/// pin-validated. Pair the adapter with App Transport Security (no arbitrary
/// loads) so cleartext traffic cannot bypass pinning.
public struct TrustPinServerTrustEvaluating: ServerTrustEvaluating {

    /// The SDK's documented `verify(domain:serverTrust:timeout:)` clamp bounds. The bridge's
    /// fail-safe deadline must never undercut the SDK's own timeout, or a
    /// caller-supplied sub-minimum timeout (clamped *up* by the SDK) would
    /// make the bridge give up before `verify` resolves.
    private static let sdkMinimumTimeout: TimeInterval = 10
    private static let sdkMaximumTimeout: TimeInterval = 120
    /// Matches the SDK's fallback for non-finite timeout values.
    private static let sdkDefaultTimeout: TimeInterval = 30
    /// Grace beyond the SDK's clamped timeout before the bridge's own
    /// fail-safe fires. Reached only if the SDK's timeout path regresses.
    private static let bridgeGracePeriod: TimeInterval = 5

    private let instance: TrustPin
    private let timeout: TimeInterval

    /// Creates an evaluator bound to a TrustPin instance.
    ///
    /// - Parameters:
    ///   - instance: The pinning context to verify against. Defaults to
    ///     `TrustPin.default`.
    ///   - timeout: Upper bound, in seconds, for one evaluation (clamped into
    ///     the SDK's documented timeout range). Defaults to 30.
    public init(instance: TrustPin = .default, timeout: TimeInterval = 30) {
        self.instance = instance
        self.timeout = timeout
    }

    /// Verifies `trust` for `host` with the pinning of the evaluator's
    /// instance.
    ///
    /// - Throws: the errors of `TrustPin.verify(domain:serverTrust:timeout:)`.
    public func evaluate(_ trust: SecTrust, forHost host: String) throws {
        // The one verification of the SDK, through its public live-verification
        // method (spec 024, R-024-21; normative 08, rule 6.3.1): platform trust,
        // the hostname, then the pins, on the trust object of this connection.
        // The adapter adds no step of its own.
        //
        // Bridge the synchronous evaluator onto the async API. The
        // verification runs in its own task; this (Alamofire delegate queue)
        // thread parks on the semaphore. `verify(timeout:)` always resolves
        // within its clamped timeout, so the bounded wait below is a
        // fail-safe, not the primary timeout: it protects the delegate queue
        // from wedging if the SDK's async timeout path ever regresses. A late
        // signal on the abandoned semaphore is harmless (the task keeps it
        // alive until after signaling).
        let outcome = OutcomeBox()
        let semaphore = DispatchSemaphore(value: 0)
        let instance = self.instance
        let timeout = self.timeout
        let serverTrust = TrustBox(trust)
        Task.detached {
            do {
                try await instance.verify(domain: host, serverTrust: serverTrust.value, timeout: timeout)
                outcome.set(nil)
            } catch {
                outcome.set(error)
            }
            semaphore.signal()
        }

        let requested = timeout.isFinite ? timeout : Self.sdkDefaultTimeout
        let clamped = min(max(requested, Self.sdkMinimumTimeout), Self.sdkMaximumTimeout)
        guard semaphore.wait(timeout: .now() + clamped + Self.bridgeGracePeriod) != .timedOut else {
            throw TrustPinErrors.timeout
        }

        if let error = outcome.take() {
            throw error
        }
    }
}

/// Thread-safe, single-assignment error slot for the sync↔async bridge.
private final class OutcomeBox: @unchecked Sendable {
    private let lock = NSLock()
    private var error: Error?

    func set(_ newError: Error?) {
        lock.lock()
        error = newError
        lock.unlock()
    }

    func take() -> Error? {
        lock.lock()
        defer { lock.unlock() }
        return error
    }
}

/// The connection's trust object, handed to the verification task. The
/// evaluator does not touch it while the task runs.
private final class TrustBox: @unchecked Sendable {
    let value: SecTrust
    init(_ value: SecTrust) { self.value = value }
}
