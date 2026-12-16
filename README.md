# TrustPin Swift SDK

[![Swift](https://img.shields.io/badge/Swift-6-orange.svg)](https://swift.org)
[![Platforms](https://img.shields.io/badge/platforms-iOS%20%7C%20macOS%20%7C%20tvOS%20%7C%20watchOS%20%7C%20visionOS-blue.svg)](#-platform-requirements)
[![License](https://img.shields.io/badge/License-TrustPin-green.svg)](LICENSE)

[TrustPin](https://trustpin.cloud/) is a modern, lightweight, and secure library for Apple platforms that enforces **SSL Certificate Pinning** in native applications. Built with Swift Concurrency and following OWASP recommendations, it prevents man-in-the-middle (MITM) attacks by validating server authenticity at the TLS level. The optional **TrustPinAttestKit** framework adds app attestation: it proves to your backend that requests come from your genuine app on a genuine Apple device.

## 🚀 Key Features

- ✅ **Modern Swift Concurrency** — `async`/`await` throughout
- ✅ **Flexible pinning modes** — strict for production, permissive for development
- ✅ **Multiple hash algorithms** — SHA-256 and SHA-512 certificate validation
- ✅ **Signed configuration** — cryptographically signed pinning payloads
- ✅ **Integration choices** — `URLSessionDelegate`, system-wide `URLProtocol`, Alamofire adapter, or static helpers
- ✅ **Intelligent caching** — a transient network hiccup never strands the app
- ✅ **Configurable, pluggable logging** — verbosity levels plus a custom log sink hook
- ✅ **Validation telemetry** — observe pin-validation verdicts, and how each verification was decided, for security monitoring
- ✅ **System trust first** — every verification checks that the system trusts the server and that its certificate is valid for the host before it checks the pins
- ✅ **Configuration-change events** — learn when the pinning configuration in use changes
- ✅ **Attestation headers hook** — a registered provider's headers ride along on HTTPS requests through the URLProtocol and Alamofire integrations
- ✅ **App attestation** — `TrustPinAttestKit` proves app and device provenance with App Attest and adds the token to your requests; assertions for sensitive operations and events for your metrics
- ✅ **Cross-platform** — iOS, macOS, watchOS, tvOS, Mac Catalyst, visionOS

---

## 📑 Table of Contents

- [Platform Requirements](#-platform-requirements)
- [Installation](#-installation)
- [Quick Setup](#-quick-setup)
- [Setup via `TrustPin-Info.plist`](#-setup-via-trustpin-infoplist-ios)
- [Embedded configuration](#-embedded-configuration)
- [Integration Approaches](#-integration-approaches)
- [Usage Examples](#-usage-examples)
- [App attestation (TrustPinAttestKit)](#-app-attestation-trustpinattestkit)
- [Pinning Modes](#-pinning-modes)
- [Certificate authority policies](#-certificate-authority-policies)
- [Error Handling](#-error-handling)
- [Logging](#-logging)
- [Monitoring Pin Validation](#-monitoring-pin-validation)
- [Best Practices](#-best-practices)
- [Limits](#-limits)
- [Migrating to 9.0.0](#-migrating-to-900)
- [Migrating to 8.0.0](#-migrating-to-800)
- [API Reference](#-api-reference)
- [Troubleshooting](#-troubleshooting)
- [Documentation, License & Support](#-documentation)

---

## 📋 Platform Requirements

| Platform     | Minimum Version |
|--------------|-----------------|
| iOS          | 15.0+           |
| macOS        | 13.0+           |
| watchOS      | 9.0+            |
| tvOS         | 15.0+           |
| Mac Catalyst | 15.0+           |
| visionOS     | 2.0+            |

Requires Xcode 27.2 or later (Swift 6.4.2 or later). Built with Swift 6 (strict concurrency); the public API is async/await throughout.

---

## 📦 Installation

### Swift Package Manager

TrustPin is distributed through Swift Package Manager.

In Xcode: **File → Add Package Dependencies**, then enter:

```
https://github.com/trustpin-cloud/swift.sdk
```

Select version `9.1.0` or later.

The package vends three products:

| Product | What it is |
|---------|------------|
| `TrustPinKit` | The SDK (binary framework) — all you need for `URLSession`-based apps |
| `TrustPinKitAlamofire` | Optional [Alamofire](https://github.com/Alamofire/Alamofire) adapter — add it only if your app networks through Alamofire; requires Alamofire 5.10 or later |
| `TrustPinAttestKit` | Optional app attestation (binary framework) — add it only if your backend verifies attestation tokens; brings `TrustPinKit` with it |

#### Manual `Package.swift`

```swift
dependencies: [
    .package(url: "https://github.com/trustpin-cloud/swift.sdk", from: "9.1.0")
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [
            .product(name: "TrustPinKit", package: "swift.sdk"),
            // Only when using Alamofire:
            .product(name: "TrustPinKitAlamofire", package: "swift.sdk")
        ]
    )
]
```

To add app attestation, also add the `TrustPinAttestKit` product (it brings
`TrustPinKit` with it):

```swift
.product(name: "TrustPinAttestKit", package: "swift.sdk")
```

---

## 🔧 Quick Setup

```swift
import TrustPinKit

let config = TrustPinConfiguration(
    organizationId: "your-org-id",
    projectId:      "your-project-id",
    publicKeys:     ["es512": "your-base64-es512-public-key"],
    mode:           .strict
)
try await TrustPin.setup(config)
```

`publicKeys`: The project's public keys, by algorithm name. TrustPin 9 needs the member `es512`: the ES512 public key of the project, in the base64 form that the TrustPin dashboard shows. Members with other names are ignored. An app built with TrustPin 9 receives its configuration after the project publishes for SDK 9 in the TrustPin dashboard.

> 💡 Find your credentials in the [TrustPin Dashboard](https://app.trustpin.cloud).
>
> ⚠️ Call `TrustPin.setup(_:)` **once** during your app's lifecycle. Setup is one-shot: a second call after success throws `TrustPinErrors.alreadyInitialized`, and concurrent setup calls throw `TrustPinErrors.invalidProjectConfig`.

`setup` performs **local validation only** — it checks your credentials, stores them, and starts a *background* fetch of the pinning configuration. It never blocks app launch on the network.

### Recommended fail-closed pattern

If your app must not start networking without a validated pinning payload, gate on `awaitConfiguration(timeout:)` and treat any error as a hard stop:

```swift
do {
    try await TrustPin.setup(config)                    // local validation only
    try await TrustPin.awaitConfiguration(timeout: 10)  // fail-closed gate: fetch + signature + integrity
} catch {
    return showRetryUI(error)                            // do NOT fall through to unpinned networking
}

let session = URLSession(
    configuration: .default,
    delegate: TrustPin.makeURLSessionDelegate(),
    delegateQueue: nil
)
```

Apps that prefer zero launch latency can skip the gate — `verify` is fail-closed and refuses connections whenever the configuration cannot be fetched and validated. To check payload state synchronously (without triggering a fetch), read `await TrustPin.isConfigurationLoaded`.

---

## 📄 Setup via `TrustPin-Info.plist` (iOS)

As an alternative to the programmatic initializer, ship the credentials in a bundled property list and load them at startup:

```swift
let config = try TrustPinConfiguration.fromPlist()
try await TrustPin.setup(config)
```

### Schema

Add `TrustPin-Info.plist` to your target's **Copy Bundle Resources** with these keys:

| Key                | Required | Type   | Notes |
| ------------------ | -------- | ------ | ----- |
| `OrganizationId`   | ✅        | String | Non-empty |
| `ProjectId`        | ✅        | String | Non-empty |
| `PublicKeys`       | ✅        | Dictionary | Member `es512`: the ES512 public key of the project, Base64. Members with other names are ignored |
| `PublicKey`        | ❌        | String | The public key that SDK versions before 9 used. Keep it when you update an app that was released with an earlier SDK version |
| `Mode`             | ❌        | String | `"strict"` (default) or `"permissive"` (lowercase only) |
| `ConfigurationURL` | ❌        | String | Must be HTTPS and point at a public host; loopback and private addresses are rejected |
| `EmbeddedConfigurationFile` | ❌ | String | Resource filename of the bundled signed configuration (see [Embedded configuration](#-embedded-configuration)) |

Keep the `PublicKey` entry when you update an app that was released with an earlier SDK version. A new app does not need it.

Unknown top-level keys are ignored, so adding fields ahead of an SDK update is safe.
The attestation keys `AttestVerifierURL` and `AttestedHosts` live in the same file; see [App attestation](#-app-attestation-trustpinattest).

### Multi-environment setup

**Per-target (recommended).** Create separate Xcode targets for `Dev` / `Staging` / `Prod`, ship a distinct `TrustPin-Info.plist` per target, and call `fromPlist()` with no arguments. The right file is resolved automatically.

**Per-scheme.** When a single target needs to swap files:

```swift
#if DEBUG
let config = try TrustPinConfiguration.fromPlist(fileName: "TrustPin-Info-Debug.plist")
#else
let config = try TrustPinConfiguration.fromPlist(fileName: "TrustPin-Info.plist")
#endif
try await TrustPin.setup(config)
```

### Notes

- **Returns a value, not a side effect.** Pass the returned `TrustPinConfiguration` to `TrustPin.setup(_:)` (or `TrustPin.instance(id:).setup(_:)` for a named instance).
- **The plist ships in the app bundle.** It is not a secret — the keys in `PublicKeys` and `PublicKey` are public keys, not secrets.
- **All parse failures collapse to `TrustPinErrors.invalidProjectConfig`.** A descriptive reason is written to `stderr` with the `[TrustPin]` prefix.
- **iOS-only API.** The Android SDK ships an equivalent file-based setup via `trustpin.json` in assets.

---

## 🧷 Embedded configuration

TrustPin fetches its signed pinning configuration online and keeps the last validated one on the device. For the one case where neither exists — an app's **very first start while every configuration source is unreachable** — you can ship a signed configuration inside the app bundle as a last-resort fallback.

```swift
let seed = Bundle.main.url(forResource: "trustpin-seed", withExtension: "b64")
try await TrustPin.setup(TrustPinConfiguration(
    organizationId: "your-org-id",
    projectId:      "your-project-id",
    publicKeys:     ["es512": "your-base64-es512-public-key"],
    embeddedConfigurationURL: seed
))
```

Or, with `TrustPin-Info.plist`, add `EmbeddedConfigurationFile` with the resource filename.

**Requirements**

- **Use it only in apps protected by RASP** (runtime application self-protection) that guards bundled resources against modification. An unprotected app must not ship an embedded configuration.
- **The file must be the unmodified signed payload** downloaded from the TrustPin dashboard for this project. It is verified with the ES512 public key of the project at `setup`; `setup` throws `invalidProjectConfig` if the file is not a bundled resource, cannot be read, or does not verify.
- **Regenerate it in your CI pipeline on every release**, so it is never older than the app that ships it. Pins expire on their own schedule — an embedded configuration whose pins have all expired is equivalent to having no fallback.

**Behaviour**

- It is never preferred over an online source or over a configuration the SDK has already fetched and validated.
- It is subject to the same integrity checks as any other configuration: a device that has already trusted a newer configuration will not accept an older embedded one.
- The Android SDK exposes the equivalent option; the file format is identical.

**Trying it with the sample app.** `Sample/TestApp` ships an empty `TrustPin-Seed.b64` resource and passes it to the SDK whenever it has content. Paste the signed payload for your project, the file for SDK 9, into that file, put the device in airplane mode, launch the app fresh (or reinstall so no earlier configuration is retained) and tap *Setup* — the log shows the configuration being served from the embedded file, and pinned requests to your domains still verify.

---

## 🛠 Integration Approaches

| Approach | Best for | Coverage |
|----------|----------|----------|
| **URLSessionDelegate** (recommended) | Most apps; precise control | Specific `URLSession` instances |
| **System-wide URLProtocol** | Third-party library protection, legacy code | HTTPS data, upload and download tasks (not WebSockets) |
| **Alamofire adapter** | Apps networking through Alamofire | Specific Alamofire `Session` instances |
| **Static helpers** | Explicit per-request pinning | Individual requests |
| **Manual verification** | Your own server-trust challenge handler, a certificate chain you hold, or a check of a server by connecting to it | One trust object, chain or connection per call |

These are the supported clients: the URLSession delegate (`TrustPin.makeURLSessionDelegate()`),
the forwarding delegate (`TrustPin.makeURLSessionDelegate(forwardingTo:)`),
`TrustPinURLProtocol` and its static helpers, the Alamofire adapter
(`TrustPinServerTrustEvaluating`), and the manual methods
`verify(domain:serverTrust:)`, `validateCertificateChain(domain:certificateChain:)` and,
on iOS, iPadOS and macOS, `validateConnection(host:port:)`.

Every integration has the same limits when the pinning configuration changes:

- A connection that is already open, in use or idle, can carry further requests after the pinning configuration changes.
- A WebSocket or another long-lived connection is checked when it is opened and is not ended when the pinning configuration changes.
- A request that was already sent is not recalled.

To close idle connections yourself, register a configuration-change listener
(`TrustPin.addConfigurationChangeListener(_:)`) and invalidate the sessions that talk
to the listed domains.

### URLSessionDelegate (default & recommended)
- Precise control — only specific `URLSession` instances are pinned
- No global state changes
- Mixes pinned and non-pinned sessions in the same app
- Already have your own session delegate? Compose them with
  `TrustPin.makeURLSessionDelegate(forwardingTo:)` — pinning answers
  server-trust challenges, everything else reaches your delegate

### Alamofire adapter (`TrustPinKitAlamofire`)
- Requires Alamofire 5.10 or later.
- One-line wiring into Alamofire's `ServerTrustManager`
- `TrustPinAttestationAdapter` adds the headers a registered attestation provider supplies
- Pair with App Transport Security: plain `http://` requests never perform a
  TLS handshake and are never pin-validated

### System-wide URLProtocol
- Pins HTTPS requests without a delegate, including those of `URLSession.shared`
- Protects third-party libraries layered over `URLSession`
- Adds the headers a registered attestation provider supplies (default instance)
- ⚠️ Applies app-wide, not to selected sessions only
- The URL protocol integration covers HTTPS data, upload and download tasks, not
  WebSocket tasks. For WebSockets, use `TrustPin.makeURLSessionDelegate()` or the
  Alamofire adapter.

### Static helpers
- Explicit per-request intent; clear migration path from legacy `URLSession` code
- Useful for tests that need to isolate pinned vs unpinned requests

---

## 🛠 Usage Examples

### URLSessionDelegate (recommended)

```swift
import TrustPinKit

final class NetworkManager {
    private let trustPinDelegate = TrustPin.makeURLSessionDelegate()
    private lazy var session = URLSession(
        configuration: .default,
        delegate: trustPinDelegate,
        delegateQueue: nil
    )

    func fetchData() async throws -> Data {
        let url = URL(string: "https://api.example.com/data")!
        let (data, _) = try await session.data(from: url)
        return data
    }
}
```

A delegate set on an individual task, through `URLSessionTask.delegate` or the
`delegate` argument of `data(for:delegate:)` and the other asynchronous methods,
receives authentication challenges before this delegate when it implements
`urlSession(_:task:didReceive:completionHandler:)`. A connection whose server-trust
challenge such a delegate answers is not pinned. Do not answer authentication
challenges in a task delegate; where one must, verify server-trust challenges there
with `verify(domain:serverTrust:)` and answer with the trust object only
when the call returns.

### Alamofire

```swift
import Alamofire
import TrustPinKit
import TrustPinKitAlamofire

// After TrustPin.setup(...):
let session = Session(serverTrustManager: ServerTrustManager(evaluators: [
    "api.example.com": TrustPinServerTrustEvaluating()
]))

// Named instances and a custom per-evaluation timeout are supported:
let pinned = TrustPinServerTrustEvaluating(instance: try TrustPin.instance(id: "payments"),
                                           timeout: 15)
```

With the Alamofire adapter, as with the other integrations, a configuration change
applies to new connections; connections that are already open may continue to carry
requests.

The evaluator blocks Alamofire's session delegate queue while verification
runs (bounded by `timeout`). The first handshake after launch may include the
pinning-configuration fetch inside that window — call
`try await TrustPin.awaitConfiguration()` once at startup to keep handshakes
fast.

To add attestation headers to Alamofire requests, install
`TrustPinAttestationAdapter` as a request adapter; it adds the headers the
instance's attestation provider supplies and never fails a request:

```swift
let session = Session(
    interceptor: Interceptor(adapters: [TrustPinAttestationAdapter()]),
    serverTrustManager: ServerTrustManager(evaluators: [
        "api.example.com": TrustPinServerTrustEvaluating()
    ]),
    redirectHandler: TrustPinAttestationRedirectHandler()  // headers re-requested on redirects
)
```

### System-wide URLProtocol

```swift
// Auto-register at setup time:
try await TrustPin.setup(config, autoRegisterURLProtocol: true)

// Or toggle manually:
TrustPin.registerURLProtocol()
TrustPin.unregisterURLProtocol()

// URLSession.shared now applies pinning automatically.
let (data, _) = try await URLSession.shared.data(from: url)
```

### Attestation headers

When an attestation provider is registered on the default instance, the
URLProtocol adds the headers it supplies to each HTTPS request it handles
before sending it. The TrustPinAttestKit framework registers itself when it is set up;
you can also register your own provider:

```swift
TrustPin.setAttestationProvider(myProvider)   // any TrustPinAttestationProvider
TrustPin.setAttestationProvider(nil)          // stop adding headers
```

Headers the request already carries are kept, a provider that does not answer
in time is skipped for that request, and a provider can never affect pinning.
Attestation headers never follow a redirect unchecked: on a redirect, the
URLProtocol, TrustPin's session delegates and the Alamofire redirect handler
remove them and ask the provider again for the new destination. A provider
declares the headers it owns in `headerNames`; a header it returns without
declaring it is ignored. An HTTPS redirect to the same host and port keeps the
`Authorization` header, and the attestation header for the new request takes it
into account; any other redirect removes it, for that request and the ones
after it. If your session uses neither TrustPin's delegate nor the
URLProtocol, do the same in your own redirect callback:

```swift
func urlSession(_ session: URLSession, task: URLSessionTask,
                willPerformHTTPRedirection response: HTTPURLResponse,
                newRequest: URLRequest,
                completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
    let previous = task.currentRequest
    Task { completionHandler(await TrustPin.redirectedRequest(newRequest, previous: previous)) }
}
```
For requests sent through your own `URLSession` (a pinning delegate, not the
URLProtocol), ask for the headers yourself, or use
`TrustPinAttest.addingAttestation(to:)` when TrustPinAttest is set up:

```swift
var request = URLRequest(url: url)
for (name, value) in await TrustPin.attestationHeaders(for: request) {
    request.setValue(value, forHTTPHeaderField: name)
}
```

### Static helpers

```swift
// async/await
let (data, _) = try await TrustPinURLProtocol.data(from: url)

// Completion handler
let task = TrustPinURLProtocol.dataTask(with: url) { data, response, error in
    // ...
}
task.resume()

// Or build a custom session with pinning enabled:
let session = URLSession.trustPinSession(configuration: .ephemeral)
```

### Manual verification

From your own server-trust challenge handler, verify the trust object of the
connection being authenticated. The call checks that the server is trusted by the
system, that its certificate is valid for the domain and that it satisfies the
pinning policy of the domain. The trust object's anchors decide platform trust.
The call evaluates
the trust object at the current time with the policies already set on it and a
hostname policy for the domain added: every policy set on the trust object must
pass as well. Trust exceptions or an evaluation date set on it are not used. The call may
change the evaluation policies, trust exceptions and evaluation date of the
trust object; do not use it while the call runs or after it times out.

```swift
import TrustPinKit

func urlSession(
    _ session: URLSession, didReceive challenge: URLAuthenticationChallenge
) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
    guard let trust = challenge.protectionSpace.serverTrust else {
        return (.performDefaultHandling, nil)
    }
    do {
        try await TrustPin.verify(domain: challenge.protectionSpace.host, serverTrust: trust)
        return (.useCredential, URLCredential(trust: trust))
    } catch {
        return (.cancelAuthenticationChallenge, nil)
    }
}
```

To check a certificate chain you hold, leaf first, use `validateCertificateChain`.
It validates the chain against the system's trust settings and the pinning policy,
offline: a certificate the chain does not contain is not fetched, so a chain without
its intermediate certificates is refused.
This does not authenticate a live connection: it does not prove that a peer holds
the private key of the certificate.

```swift
let outcome = try await TrustPin.validateCertificateChain(
    domain: "api.example.com",
    certificateChain: pemBundle   // or [SecCertificate], leaf first
)
```

To check a server by connecting to it, use `validateConnection(host:port:)`. It opens
a TLS connection to the host and port, checks that the server is trusted by the system,
that its certificate is valid for the host and that it satisfies the pinning policy of
the domain, then closes the connection without sending a request. This validates the connection made by this call only. It does not validate any other
connection your app opens.

```swift
let outcome = try await TrustPin.validateConnection(host: "api.example.com")
// or: validateConnection(host: "api.example.com", port: 8443, timeout: 15)
```

The connection is made the way the system is configured to connect. When a proxy is
set in the system settings, the check goes through it.

This method is offered on iOS, iPadOS and macOS, Mac Catalyst and iPhone and iPad apps
on Apple Vision Pro included. It is not offered on tvOS, watchOS or in native visionOS
apps. Pinning of the connections your app makes is the same on every platform.

When no connection can be made to the host, the call throws `invalidServerCert`.

Pass hostnames in ASCII form: an internationalized name is passed in its `xn--`
form, and a URL, a port, a path or user information is not accepted. Every manual
method returns how the verification was decided (`TrustPinVerificationOutcome`);
the result may be ignored.

---

## 🛡 App attestation (TrustPinAttestKit)

`TrustPinAttestKit` proves to your backend that requests come from your genuine
app on a genuine Apple device, using Apple's App Attest and the verifier you
run. It ships as a second framework next to `TrustPinKit` (Swift Package Manager
product `TrustPinAttestKit`) and is released at the same
version. Import `TrustPinAttestKit`; its API lives on the `TrustPinAttest`
type.

### Configuration

Add two keys to the same `TrustPin-Info.plist` that holds your pinning
configuration:

| Key | Required | Type | Notes |
| --- | --- | --- | --- |
| `AttestVerifierURL` | ✅ | String | HTTPS base URL of your attestation verifier, without the version segment (`https://api.example.com/attest`) |
| `AttestedHosts` | ✅ | Array of String | Hosts that receive the `TrustPin-Attestation` header; `*.example.com` covers one label. IP addresses are not accepted |

Register the verifier's domain in your TrustPin project: calls to the
verifier are pinned by the `TrustPin` instance with the same identifier, and
in strict mode an unregistered verifier host is never reached. The app needs
the App Attest entitlement (`com.apple.developer.devicecheck.appattest-environment`).

### Setup

Set up pinning first, then attestation:

```swift
import TrustPinKit
import TrustPinAttestKit

try await TrustPin.setup(.fromPlist())
try await TrustPinAttest.setup(.fromPlist())
TrustPinAttest.bindToHeader("Authorization")   // bind tokens to the session
TrustPinAttest.prefetch()                       // so the first request does not wait
```

### Where the header comes from

- **Automatically** on requests to the configured hosts that go through
  `TrustPinURLProtocol` (default instance) or an Alamofire session using
  `TrustPinAttestationAdapter`.
- **Your own `URLSession`** (a pinning delegate cannot change headers):

  ```swift
  let request = await TrustPinAttest.addingAttestation(to: URLRequest(url: url))
  ```

- **Any other client**: read the token with `try await TrustPinAttest.getToken()` and send it as the `TrustPin-Attestation` header.

The SDK never blocks or fails your requests. When no token is available the
request is sent without the header and your backend decides how to treat it.

### Binding

`setTokenBinding(_:)` binds every token to a value of your choice;
`bindToHeader("Authorization")` binds each request's token to that header's
value on the request. The value never leaves the device. A change of binding
renews the token.

`prefetch()` with `bindToHeader(_:)` attests early but cannot bind (there is no
request yet): the first bound request renews the token once more, cheaply. If
your verifier requires a binding, nothing can be prefetched until one is
known; use `setTokenBinding(_:)` with the session value before `prefetch()`.
With header binding, `getToken()` returns a token bound to the most recent request
this instance saw; use `setTokenBinding(_:)` for clients that send no such
request. `setTokenBinding(nil)` removes the fixed binding only;
`bindToHeader(nil)` stops header binding and also clears a fixed binding.

### State and logging

`TrustPinAttest.state` is `unavailable`, `attesting`, `ready(expiresAt:)` or
`failed(_, retryAt:)`; `setStateListener(_:)` observes changes. Like every
TrustPin enum, `TrustPinAttestState` and `TrustPinAttestError` may gain cases
in a minor release: switch over them with `@unknown default`.
`TrustPinAttest.set(logLevel:)` and `TrustPinAttest.setLogSink(_:)` control the
framework's own logging, off by default.
`TrustPinAttest.setLogSink(TrustPinAttestClosureLogSink { level, instanceId, message in … })`
routes the attestation framework's log to your pipeline; pass `nil` to restore
the default sink. `await TrustPinAttest.reset()` discards the attested key
so the next request attests a new one.

### Verifier compatibility

Each of TrustPinAttestKit 7.1.0 and later requires an attestation verifier at contract version 2
or later: verifier 1.0.0 or later. With an older verifier the state is
`failed(.verifierIncompatible, …)` and no header is sent. Verifier 2.0.0 is the current release.

### Sensitive operations

For an operation your backend must not accept on a reused token alone (a
payment, a change of beneficiary), ask for an assertion bound to the operation:

```swift
// With header binding, let the framework see this request's Authorization value first.
request = await TrustPinAttest.addingAttestation(to: request)
let headers = try await TrustPinAttest.assertionHeaders(payloadDigest: Data(SHA256.hash(data: body)))
for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
```

Add both headers to the request, and have your backend pass them with its own
digest to your verifier. Each call costs one round trip to the verifier besides
your request. For endpoints that reuse the token, a short token lifetime and a
required binding are the recommended configuration.

### Events

`TrustPinAttest.setEventListener { event in … }` or
`for await event in TrustPinAttest.events` deliver durations, waits, key counts
and reasons for your metrics (`TrustPinAttestEvent`; switch over it with
`@unknown default`). Events never carry a token, a key or a device identifier;
if you forward them to a third party, that disclosure is yours to make.

### App extensions

Use TrustPinAttestKit from the app process. App extensions that share the app's
Keychain are not supported.

### Support flow

`failed(.unsupportedDevice, …)` after repeated key rejections, or a refusal that
persists, is cleared by `await TrustPinAttest.reset()` once the cause is fixed;
a device that keeps failing after a reset should be reported to your verifier's
operator with the time of the attempt, which the verifier logs.

### Simulators

Simulators cannot run App Attest. For development, your verifier's operator
can issue a debug token; set it as `TRUSTPIN_DEBUG_TOKEN` in the Xcode scheme's
environment (never in the app bundle). On devices without App Attest the
state is `failed(.unsupportedDevice, …)` and no header is sent.

---

## 🎯 Pinning Modes

| Mode | Behaviour |
|------|-----------|
| **`.strict`** | Throws `TrustPinErrors.domainNotRegistered` for unregistered domains. Recommended for production. |
| **`.permissive`** | Allows unregistered domains to bypass pinning. For development / dynamic endpoints. |

In both modes a connection is refused, before any pin is checked, when the server is not
trusted by the system or its certificate does not list the host among its alternative
names (`platformTrustFailed`), when the host is not a valid hostname in ASCII form, and
when the pinning configuration lists the host's domain twice
(`configurationValidationFailed`). The mode decides only what happens to a host your
project does not register.

A registered domain also covers the hosts one label below it: with `example.com`
registered, `api.example.com` is checked against the pins of `example.com` in both
modes, whatever certificate its server presents, unless `api.example.com` is
registered itself.

---

## 🏛 Certificate authority policies

Configurations may carry certificate authority policies. Matching is enabled per platform where it is supported; where it is not, a certificate authority policy never authorizes a connection and the outcome reports it.

A certificate authority policy names, for a domain, the certificate authority whose
certificates it accepts: either the authority that signed the server's certificate
(`issuer`) or the root certificate the system's trust evaluation ended at (`root`).

Since 8.0.0:

| Where the app runs | Certificate authority policies |
|--------------------|--------------------------------|
| iOS and iPadOS 17.5 and later, iPhone and iPad apps on Apple Vision Pro included | Applied |
| Native macOS apps on macOS 27 and later | Applied |
| Earlier iOS, iPadOS and macOS versions, Mac Catalyst apps, iPhone and iPad apps on a Mac, tvOS, watchOS, native visionOS apps | Not applied: only the leaf pins of a domain apply |

Where matching is enabled:

- Leaf pins are checked first. A certificate authority policy decides only when no leaf
  pin of the domain matched.
- An authorization applies only to the domain it was approved for, only until it
  expires, and only from a configuration the SDK downloaded for this project. An
  embedded configuration never grants one.
- A connection is always checked against the system's trust settings and the hostname
  first; a policy never makes a server the system does not trust acceptable.
- On a platform where the SDK cannot identify the certificate authority of a connection reliably, a certificate authority policy does not match and the leaf pins of the domain apply. The outcome reports this.

Every platform:

- Every verification reports how it was decided (`TrustPinVerificationOutcome`): whether
  it was accepted, which kind of pin matched (`TrustPinMatchedPin`) and whether the
  domain's certificate authority policy matched or why it could not
  (`TrustPinCACoverage`). The manual methods return it, and
  `TrustPinValidationListener.onValidationOutcome(instanceId:domain:outcome:)` receives
  it. Reading the outcome never changes a decision.

---

## 📊 Error Handling

Switch on `TrustPinErrors` to drive your response policy:

```swift
do {
    try await TrustPin.verify(domain: "api.example.com", serverTrust: trust)
} catch TrustPinErrors.platformTrustFailed {
    // The server is not trusted by the system, or not valid for the domain.
    handleUntrustedServer()
} catch TrustPinErrors.domainNotRegistered {
    // Strict mode only: domain is not in your pinning configuration.
    handleUnregisteredDomain()
} catch TrustPinErrors.pinsMismatch {
    // Certificate doesn't match any configured pin — potential MITM.
    handleSecurityThreat()
} catch TrustPinErrors.allPinsExpired {
    handleExpiredPins()
} catch TrustPinErrors.invalidServerCert {
    handleInvalidCertificate()
} catch TrustPinErrors.invalidProjectConfig {
    handleConfigurationError()
} catch TrustPinErrors.errorFetchingPinningInfo {
    // Transient network / configuration fetch problem.
    handleNetworkError()
} catch TrustPinErrors.configurationValidationFailed {
    handleSignatureError()
} catch TrustPinErrors.configIntegrityFailed {
    // Configuration failed an integrity check — hard stop.
    handleIntegrityFailure()
}
```

| Error | Meaning |
|-------|---------|
| `platformTrustFailed` | New in 8.0.0. The server's certificate chain is not trusted by the system, or is not valid for the domain. Refused in every pinning mode and reported to the validation listener. Not a pin verdict |
| `invalidServerCert` | The server certificate is missing, malformed, or could not be parsed. Also thrown when the domain or host passed to a verification method is not a valid hostname, when `validateConnection` cannot connect to the host, when a chain passed to `validateCertificateChain` is empty, malformed or longer than the SDK accepts, and when the domain has no leaf pin and the certificate its certificate authority policy needs was not available for the connection |
| `configIntegrityFailed` | No acceptable configuration is available, for example one published for another project. Later calls fail the same way until an acceptable configuration is served. On macOS, also thrown by setup when the app lacks the application-identifier entitlement |

Like every TrustPin enum, `TrustPinErrors` may gain cases: keep an `@unknown default`
branch in a `switch`.

---

## 🔍 Logging

```swift
TrustPin.set(logLevel: .debug)
// Levels: .none, .error, .info, .debug
```

Logging is **off by default** (`.none`). Set a level before `setup` for complete
logging coverage. Use `.error` or `.none` in production.

By default, log output goes to unified logging (`os.Logger`, subsystem
`cloud.trustpin.swift`, category = instance id). To route messages into your
own logging pipeline instead, install a global `TrustPinLogSink`. One sink
serves all instances and receives every message after per-instance level
filtering, tagged with the producing instance id:

```swift
TrustPin.setLogSink(TrustPinClosureLogSink { level, instanceId, message in
    myLogger.log("[\(instanceId)] \(message)")
})

TrustPin.setLogSink(nil)   // restore the default sink
```

Sinks are called synchronously from SDK internals, including TLS-handshake
paths: keep them fast and non-blocking, don't perform I/O inline, and never
call back into TrustPin from a sink.

---

## 📡 Monitoring Pin Validation

To feed pin-validation verdicts into your security monitoring — for example,
reporting suspected MITM attempts to your backend — install a global
`TrustPinValidationListener`:

```swift
final class SecurityMonitor: TrustPinValidationListener {
    func onValidationFailure(instanceId: String, domain: String,
                             error: TrustPinErrors, presentedCertificate: Data) {
        // Fires for definitive verdicts: .pinsMismatch, .allPinsExpired,
        // .domainNotRegistered, and for .platformTrustFailed (the server is not
        // trusted by the system or not valid for the domain; not a pin verdict),
        // and for .invalidServerCert when a domain without a leaf pin is refused
        // because its certificate-authority policy could not be checked.
        // `presentedCertificate` is the DER-encoded leaf as received from the
        // network — treat it as untrusted input.
    }

    func onValidationSuccess(instanceId: String, domain: String) {
        // Optional — default implementation does nothing.
    }

    func onValidationOutcome(instanceId: String, domain: String,
                             outcome: TrustPinVerificationOutcome) {
        // Optional — called after every verification, accepted or rejected,
        // in addition to the two methods above.
    }
}

TrustPin.setValidationListener(SecurityMonitor())   // pass nil to detach
```

The listener is **observe-only**: it is invoked strictly after the verdict is
decided and cannot veto, approve, or alter a connection. Transient conditions
(configuration fetch failures, timeouts) and permissive-mode connections to
unregistered domains produce no success or failure callback;
`onValidationOutcome` reports them too. Like log sinks, listeners are
called synchronously from TLS-handshake paths — keep them non-blocking and
never call back into TrustPin.

---

## 🏗 Best Practices

### Security
- Always use `.strict` mode in production.
- Rotate pins before expiration; monitor pin-validation failures.
- Use HTTPS for all pinned domains.

### Setup
- Call `TrustPin.setup()` exactly once at app launch.
- Treat setup errors as hard stops — don't construct an unpinned `URLSession` on the failure path.
- Gate on `awaitConfiguration(timeout:)` before constructing pinned sessions when your app must not run without a validated payload.

### Development workflow
- Start in `.permissive` mode during development, then switch to `.strict` for production.
- Use `.debug` log level when troubleshooting; revert to `.error` or `.none` for release builds.

---

## ⚖️ Limits

What your app can and cannot rely on:

- Setup fails when the device clock is set earlier than the time the embedded configuration was signed. Correct the device clock.
- Expiry dates are evaluated with the device clock. On a device whose clock is wrong, a pin or an authorization can count as valid for longer or shorter than intended.
- Protection against an older configuration does not survive removal of the app or of its data.
- A pin or an authorization that was removed stops being accepted once the app has received the newer configuration. Until then the previous configuration can stay in use. Connections that are already open are not closed.
- On a platform where the SDK cannot identify the certificate authority of a connection reliably, a certificate authority policy does not match and the leaf pins of the domain apply. The outcome reports this.
- Pass hostnames in ASCII form. An internationalized name is passed in its `xn--` form.
- A server certificate must list the host among its alternative names. A certificate that names the host only in its common name is rejected.
- The pinning configuration has a maximum size. A larger configuration is not accepted, and the configuration already in use stays in use. TrustPin's publishing tools warn before such a configuration is published.
- A connection that is already open, in use or idle, can carry further requests after the pinning configuration changes.
- A WebSocket or another long-lived connection is checked when it is opened and is not ended when the pinning configuration changes.
- A request that was already sent is not recalled.
- Pinning does not protect against code that already runs inside your app or that can change your app's data on the device.

---

## 🔁 Migrating to 9.0.0

9.0.0 is a major release.

- TrustPin 9 needs the ES512 public key of your project. Add `PublicKeys` with the
  member `es512` to `TrustPin-Info.plist`, or pass `publicKeys` in code.
- An app built with TrustPin 9 receives its configuration after the project publishes
  for SDK 9 in the TrustPin dashboard.
- An embedded configuration file, and a file that you serve at your own configuration
  URL, must be the file for SDK 9.
- Keep the `PublicKey` entry when you update an app that was released with an earlier
  SDK version. A new app does not need it.
- The initializers of `TrustPinConfiguration` that take `publicKey:` without
  `publicKeys:` are unavailable. Use
  `init(organizationId:projectId:publicKeys:publicKey:mode:configurationURL:embeddedConfigurationURL:)`.
  The property `publicKey` is now optional.

---

## 🔁 Migrating to 8.0.0

8.0.0 is a major release. Each change below says who is affected and what to do.

**Installation**

- TrustPin 8.0.0 and later are installed with Swift Package Manager only (see
  [Installation](#-installation)); 7.1.0 is the last version published to CocoaPods. An
  app that used the `TrustPinKit` or `TrustPinAttestKit` pods removes them from its
  `Podfile` and adds the `swift.sdk` package instead.

**Removed methods**

- `verify(domain:certificate:)` and `verify(domain:certificate:timeout:)` are removed,
  instance and static. A single certificate cannot show that the system trusts the
  server. From your own server-trust challenge handler, call
  `verify(domain:serverTrust:)` with the trust object of the connection; for a chain
  you hold, leaf first, call `validateCertificateChain(domain:certificateChain:)`
  (see [Manual verification](#manual-verification)).
- `fetchCertificate(host:port:)` and `fetchCertificate(host:port:timeout:)` are removed,
  instance and static, and no method returns a server's certificate. To check a server,
  call `validateConnection(host:port:)` (iOS, iPadOS and macOS, Mac Catalyst included):
  it connects, checks the server against the system and the pinning policy, and closes
  the connection without sending a request. When no connection can be made to the host,
  it throws `invalidServerCert`, where `fetchCertificate` passed the system's own error
  through. On tvOS, watchOS and in native visionOS apps, authenticate a connection to
  the server with a pinned session, or verify the trust object in your own server-trust
  challenge handler with `verify(domain:serverTrust:)`; cancel the challenge if you do
  not want the request to be sent.

**Verification**

- Manual verification now checks that the server is trusted by the system and that its
  certificate is valid for the domain before the pins, as connections always did. A
  certificate the system does not trust, a test certificate authority included, now
  fails with `platformTrustFailed`.
- `TrustPinErrors` has a new case, `platformTrustFailed`. A `switch` over
  `TrustPinErrors` handles it; keep an `@unknown default` branch for later additions.
- `platformTrustFailed` is also reported to `TrustPinValidationListener.onValidationFailure`
  for a connection refused on the handshake. A listener that treats every reported
  failure as a pin mismatch checks the error first.
- A server certificate must list the host among its alternative names. A certificate
  that names the host only in its common name is rejected with `platformTrustFailed`, in
  every pinning mode.
- The `domain` argument of a verification method is a bare hostname, written in ASCII
  form, or an IP address. A URL, a port, a path or user information is no longer
  accepted, and nothing is removed to make it fit: such a call throws
  `invalidServerCert` in every pinning mode. Pass the host.
- Hostnames are no longer converted from Unicode. Pass the `xn--` form of an
  internationalized name; a name written in Unicode is rejected in every pinning mode.
- The Alamofire adapter reports a server the system does not trust with
  `platformTrustFailed` instead of `invalidServerCert`.
- `TrustPinAttestKit`: `attestedHosts` (and `AttestedHosts` in `TrustPin-Info.plist`)
  are written in ASCII form, an internationalized name in its `xn--` form. A host
  written in Unicode makes setup fail with `invalidConfiguration`, and a request whose
  host is written in Unicode is not attested.

**Configuration**

- A configuration is bound to its project: a configuration published for another
  project is refused with `configIntegrityFailed`. Check that the organization, the
  project and the public key in your app's configuration belong to the same project.
- A domain listed twice in the pinning configuration fails verification for that domain
  in every pinning mode, with `configurationValidationFailed`. Remove the duplicate entry
  in your project.
- An embedded configuration must be a copy of a configuration that was published for
  the project. A download older than the embedded configuration, or of the same version
  with other content, is refused; an embedded configuration newer than anything
  published makes every download refused until a newer version is published.
- Configurations are read more strictly. A configuration published with current TrustPin
  tools meets every rule; publish again with current tools if setup or verification
  reports `configurationValidationFailed` for a configuration signed with an older tool.
- When one download location returns a configuration the SDK does not accept, the SDK
  no longer stops: it keeps looking for an acceptable configuration. No action is
  needed. `configIntegrityFailed` is thrown when no acceptable configuration is
  available, and later calls fail the same way until an acceptable configuration is
  served.

**Platforms**

- On macOS — including Mac Catalyst apps and iOS apps running on a Mac — the app must be signed with the application-identifier entitlement for its own App ID; an app with a legacy App ID prefix lists `$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)` first. Without it, setup fails with `configIntegrityFailed`. Developer ID apps can have the entitlement through a provisioning
  profile.
- The URL protocol integration covers HTTPS data, upload and download tasks, not
  WebSocket tasks. For WebSockets, use `TrustPin.makeURLSessionDelegate()` or the
  Alamofire adapter.

**Custom configuration URL**

- Operators who serve the pinning configuration from a custom configuration URL (`configurationURL`):
  serve the exact signed file. A download with whitespace before or after the
  configuration, or with a byte order mark, is not accepted.

**Additions that need no change**

- `verify(domain:serverTrust:)` and `validateCertificateChain(domain:certificateChain:)`
  return how the verification was decided (`TrustPinVerificationOutcome`); the result
  may be ignored.
- `TrustPinValidationListener.onValidationOutcome(instanceId:domain:outcome:)` has an
  empty default implementation: a listener written for 7.x compiles unchanged.
- `addConfigurationChangeListener(_:)` reports changes of the pinning configuration in
  use.
- Configurations may carry certificate authority policies; matching is enabled per
  platform where it is supported (see [Certificate authority policies](#-certificate-authority-policies)).

---

## 📚 API Reference

### Core types

- **`TrustPin`** — main SDK interface; default singleton + named multi-instances
- **`TrustPinConfiguration`** — value type grouping all setup options; supports `fromPlist(_:fileName:)`
- **`TrustPinMode`** — pinning behaviour (`.strict`, `.permissive`)
- **`TrustPinURLProtocol`** — `URLProtocol` for system-wide pinning
- **`TrustPinErrors`** — error cases (see [Error Handling](#-error-handling))
- **`TrustPinLogLevel`** — logging verbosity (`.none`, `.error`, `.info`, `.debug`)
- **`TrustPinLogSink`** / **`TrustPinClosureLogSink`** — pluggable log transport (see [Logging](#-logging))
- **`TrustPinValidationListener`** — observe-only validation telemetry hook (see [Monitoring Pin Validation](#-monitoring-pin-validation))
- **`TrustPinVerificationOutcome`**, **`TrustPinMatchedPin`**, **`TrustPinCACoverage`** — how a verification was decided (see [Certificate authority policies](#-certificate-authority-policies))
- **`TrustPinConfigurationChange`**, **`TrustPinConfigurationChangeListener`**, **`TrustPinListenerRegistration`** — configuration-change events
- **`TrustPinServerTrustEvaluating`** *(TrustPinKitAlamofire)* — Alamofire `ServerTrustEvaluating` adapter

### Methods

```swift
// ── Instances ─────────────────────────────────────────────────────────────

static let `default`: TrustPin
static func instance(id: String) throws -> TrustPin
    // `id` must match `^[a-zA-Z0-9._-]+$` — dot-separated reverse-DNS strings
    // like `"com.example.app"` are accepted. Throws `.invalidProjectConfig` if
    // `id` is `"default"`, empty, or contains disallowed characters.

// ── Setup ─────────────────────────────────────────────────────────────────

func setup(_ configuration: TrustPinConfiguration) async throws
static func setup(_ configuration: TrustPinConfiguration,
                  autoRegisterURLProtocol: Bool = false) async throws
static func TrustPinConfiguration.fromPlist(
    _ bundle: Bundle = .main,
    fileName: String = "TrustPin-Info.plist"
) throws -> TrustPinConfiguration

// Embedded (last-resort) configuration — see "Embedded configuration" above.
TrustPinConfiguration(organizationId: String, projectId: String,
                      publicKeys: [String: String], publicKey: String? = nil,
                      mode: TrustPinMode = .strict, configurationURL: URL? = nil,
                      embeddedConfigurationURL: URL? = nil)

// ── Readiness gate ────────────────────────────────────────────────────────

// Waits for the configuration to be fetched, signature-verified, and accepted
// by the integrity check. `timeout` is in seconds, default 30, clamped to [10, 120].
func awaitConfiguration(timeout: TimeInterval = 30) async throws
static func awaitConfiguration(timeout: TimeInterval = 30) async throws

// Synchronous payload-state read — never triggers a fetch.
var isConfigurationLoaded: Bool { get async }
static var isConfigurationLoaded: Bool { get async }

// ── Verification ──────────────────────────────────────────────────────────

// `timeout` is in seconds, default 30, clamped to [10, 120]. Each method
// returns the outcome; the result may be ignored.
@discardableResult
func verify(domain: String, serverTrust: SecTrust,
            timeout: TimeInterval = 30) async throws -> TrustPinVerificationOutcome
@discardableResult
static func verify(domain: String, serverTrust: SecTrust,
                   timeout: TimeInterval = 30) async throws -> TrustPinVerificationOutcome

// Offline: does not authenticate a live connection. The chain is leaf first,
// as [SecCertificate] or as a PEM bundle (String).
@discardableResult
func validateCertificateChain(domain: String, certificateChain: [SecCertificate],
                              timeout: TimeInterval = 30) async throws -> TrustPinVerificationOutcome
@discardableResult
static func validateCertificateChain(domain: String, certificateChain: [SecCertificate],
                                     timeout: TimeInterval = 30) async throws -> TrustPinVerificationOutcome

// iOS, iPadOS and macOS (Mac Catalyst included); not on tvOS, watchOS or native
// visionOS. Connects to the host, checks the server, closes without sending a
// request; validates this connection only. `port` defaults to 443.
@discardableResult
func validateConnection(host: String, port: Int = 443,
                        timeout: TimeInterval = 30) async throws -> TrustPinVerificationOutcome
@discardableResult
static func validateConnection(host: String, port: Int = 443,
                               timeout: TimeInterval = 30) async throws -> TrustPinVerificationOutcome

// ── Configuration changes ─────────────────────────────────────────────────

// Called after the pinning configuration in use changes; cancel() stops it.
@discardableResult
func addConfigurationChangeListener(
    _ listener: any TrustPinConfigurationChangeListener) -> TrustPinListenerRegistration
@discardableResult
static func addConfigurationChangeListener(
    _ listener: any TrustPinConfigurationChangeListener) -> TrustPinListenerRegistration

// ── URLSession integration ────────────────────────────────────────────────

func makeURLSessionDelegate() -> any URLSessionDelegate
static func makeURLSessionDelegate() -> any URLSessionDelegate

// Composes pinning with an existing app delegate: server-trust challenges get
// the pinning verdict, every other callback reaches `delegate` unchanged.
func makeURLSessionDelegate(forwardingTo delegate: any URLSessionDelegate) -> any URLSessionDelegate
static func makeURLSessionDelegate(forwardingTo delegate: any URLSessionDelegate) -> any URLSessionDelegate

static func registerURLProtocol()
static func unregisterURLProtocol()

// ── Attestation ───────────────────────────────────────────────────────────

// Headers a registered provider supplies are added to HTTPS requests sent
// through the URLProtocol (default instance) and the Alamofire adapter.
// Nothing changes until a provider is registered; nil removes it.
func setAttestationProvider(_ provider: (any TrustPinAttestationProvider)?)
static func setAttestationProvider(_ provider: (any TrustPinAttestationProvider)?)

// The provider's headers for a request, for sessions you build yourself.
// Empty when no provider is set, the request is not HTTPS, or the provider
// does not answer in time.
func attestationHeaders(for request: URLRequest) async -> [String: String]
static func attestationHeaders(for request: URLRequest) async -> [String: String]
func redirectedRequest(_ request: URLRequest) async -> URLRequest
static func redirectedRequest(_ request: URLRequest) async -> URLRequest

protocol TrustPinAttestationProvider: Sendable {
    var headerNames: Set<String> { get }
    func attestationHeaders(for request: URLRequest) async -> [String: String]
}

// TrustPinKitAlamofire
struct TrustPinAttestationAdapter: RequestAdapter { init(instance: TrustPin = .default) }
struct TrustPinAttestationRedirectHandler: RedirectHandler { init(instance: TrustPin = .default) }

// ── Logging ───────────────────────────────────────────────────────────────

func set(logLevel: TrustPinLogLevel)
static func set(logLevel: TrustPinLogLevel)

// Global log sink; one sink serves all instances. Pass nil to restore the
// default sink (unified logging).
static func setLogSink(_ sink: TrustPinLogSink?)

// ── Validation telemetry ──────────────────────────────────────────────────

// Global observe-only listener for pin-validation verdicts; nil detaches.
static func setValidationListener(_ listener: TrustPinValidationListener?)
```

### `TrustPinAttest`

```swift
// Instances pair with the TrustPin instance of the same id.
static let `default`: TrustPinAttest
static func instance(id: String) throws -> TrustPinAttest
static let headerName: String                       // "TrustPin-Attestation"
static let assertionHeaderName: String              // "TrustPin-Assertion"

func setup(_ configuration: TrustPinAttestConfiguration) async throws
func prefetch()
func getToken() async throws -> String
func addingAttestation(to request: URLRequest) async -> URLRequest
func attestationHeaders(for request: URLRequest) async -> [String: String]
func assertionHeaders(payloadDigest: Data) async throws -> [String: String]
func setTokenBinding(_ value: String?)
func bindToHeader(_ name: String?)
var state: TrustPinAttestState { get }
func setStateListener(_ listener: (@Sendable (TrustPinAttestState) -> Void)?)
func setEventListener(_ listener: (@Sendable (TrustPinAttestEvent) -> Void)?)
var events: AsyncStream<TrustPinAttestEvent> { get }
func reset() async
func set(logLevel: TrustPinAttestLogLevel)
// Every call above also exists as a static convenience on `default`.
static func setLogSink(_ sink: (any TrustPinAttestLogSink)?)
struct TrustPinAttestClosureLogSink: TrustPinAttestLogSink {
    init(_ handler: @escaping @Sendable (TrustPinAttestLogLevel, String, String) -> Void)
}

struct TrustPinAttestConfiguration {
    init(verifierURL: URL, attestedHosts: [String]) throws
    static func fromPlist(_ bundle: Bundle = .main, fileName: String = "TrustPin-Info.plist") throws -> TrustPinAttestConfiguration
}

enum TrustPinAttestState { case unavailable, attesting, ready(expiresAt: Date), failed(TrustPinAttestError, retryAt: Date) }
enum TrustPinAttestError { case invalidConfiguration, alreadyInitialized, notSetUp, unsupportedDevice,
                           evidenceUnavailable, bindingRequired, attestationFailed(reasons: [String]), verifierUnavailable,
                           verifierIncompatible, invalidDigest }
enum TrustPinAttestEvent { case keyGenerated, keyReplaced(count: Int), attestationSucceeded(duration: TimeInterval),
                           refused(retryAt: Date), attestationFailed(reasons: [String], retryAt: Date),
                           refreshSucceeded(duration: TimeInterval), refreshFailed(TrustPinAttestError),
                           waitEntered(until: Date), waitCleared, deviceUnsupported, verifierUnavailable,
                           assertionSucceeded(duration: TimeInterval), assertionFailed(TrustPinAttestError) }
// All three enums may gain cases in a minor release; switch with `@unknown default`.
```

### `TrustPinURLProtocol` helpers

```swift
// Async/await
TrustPinURLProtocol.data(for: URLRequest, using: URLSession? = nil) async throws -> (Data, URLResponse)
TrustPinURLProtocol.data(from: URL, using: URLSession? = nil) async throws -> (Data, URLResponse)
TrustPinURLProtocol.download(for: URLRequest, using: URLSession? = nil) async throws -> (URL, URLResponse)
TrustPinURLProtocol.download(from: URL, using: URLSession? = nil) async throws -> (URL, URLResponse)

// Completion handler
TrustPinURLProtocol.dataTask(with:using:completionHandler:) -> URLSessionDataTask
TrustPinURLProtocol.downloadTask(with:using:completionHandler:) -> URLSessionDownloadTask

// URLSession factory
URLSession.trustPinSession(configuration: URLSessionConfiguration = .default,
                           delegate: URLSessionDelegate? = nil,
                           delegateQueue: OperationQueue? = nil) -> URLSession
```

---

## 🐛 Troubleshooting

### Setup fails with `invalidProjectConfig`
- Verify organization ID, project ID, and public keys against the dashboard.
- Check for stray whitespace or newlines in credentials.
- Ensure each public key is properly base64-encoded.
- Avoid concurrent setup calls — only one `TrustPin.setup()` per app lifecycle.
- With an embedded configuration: check the device clock (see [Limits](#-limits)).

### Setup fails with `configIntegrityFailed` on macOS
- Sign the app with the application-identifier entitlement for its own App ID (a provisioning profile; Developer ID
  apps can have one). See [Migrating to 8.0.0](#-migrating-to-800).

### Certificate verification fails
- Confirm the domain is registered in the TrustPin dashboard.
- Pass a hostname in ASCII form, not a URL.
- `platformTrustFailed`: the server is not trusted by the system, or its
  certificate does not list the host among its alternative names.
- Verify pins haven't expired.
- Test with `.permissive` mode first.

### Network requests hang
- Confirm you're using the correct `URLSession` delegate.
- Check for retain cycles on `URLSession`.
- Verify network connectivity.

### System-wide pinning not working
- Ensure `autoRegisterURLProtocol: true` was used during setup (or call `registerURLProtocol()` explicitly).
- Test with HTTPS URLs — HTTP is ignored.
- Confirm `URLProtocol` hasn't been unregistered elsewhere.
- WebSocket tasks are not covered by the URL protocol; pin them with the URLSession delegate or the Alamofire adapter.

### Attestation header missing (requests answered 401 by your backend)
- Read `TrustPinAttest.state`, or set `TrustPinAttest.set(logLevel: .debug)` and look at the log.
- `failed(.attestationFailed(reasons:), …)`: your verifier rejected the app. Check that its policy lists your team ID and bundle identifier and that the App Attest entitlement is on the App ID. `reasons` carries the verifier's codes, or one the framework supplies itself: `http_<status>` for an error response without a readable body, `invalid_key` or `invalid_input` for a local App Attest failure. After a refusal the framework waits before trying again, also across launches. Once the cause is fixed, `await TrustPinAttest.reset()` retries at once.
- `failed(.verifierUnavailable, …)` in strict mode: register the verifier's domain in your TrustPin project; an unregistered host is never reached.
- `failed(.verifierIncompatible, …)`: your verifier is older than this version of the framework requires (see [Verifier compatibility](#verifier-compatibility)); update it, nothing on the app side changes.
- `assertionHeaders(payloadDigest:)` throws `invalidDigest`: pass the 32-byte SHA-256 digest itself, not its hex or base64 text.
- `failed(.bindingRequired, …)`: your verifier requires a binding; call `setTokenBinding(_:)` or `bindToHeader(_:)` before the first request.
- `failed(.unsupportedDevice, …)`: simulators, devices without App Attest, or devices where App Attest keeps rejecting new keys; use a debug token on simulators (see [Simulators](#simulators)).
- No header on a request that should carry one: the host must match `AttestedHosts`, and a session with a pinning delegate needs `addingAttestation(to:)`.

### Debug steps
1. Enable debug logging: `TrustPin.set(logLevel: .debug)` (and `TrustPinAttest.set(logLevel: .debug)`)
2. Test in `.permissive` mode first
3. Re-verify credentials in the dashboard
4. Check pin expiration dates

---

## 📖 Documentation

- **API documentation**: [TrustPinKit](https://docs.trustpin.cloud/sdk/swift) · [TrustPinAttestKit](https://docs.trustpin.cloud/attestation/sdk/swift)
- **Dashboard**: [TrustPin Cloud Console](https://app.trustpin.cloud)
- **Support**: [Contact TrustPin](https://trustpin.cloud/)

## 📝 License

This project is licensed under the TrustPin Binary License Agreement — see [LICENSE](LICENSE).

**Commercial License**: for enterprise licensing or custom agreements, contact [contact@trustpin.cloud](mailto:contact@trustpin.cloud).

**Attribution required**: applications using this software must display *"Uses TrustPin™ technology – https://trustpin.cloud"*.

## 🤝 Support

- 📧 [support@trustpin.cloud](mailto:support@trustpin.cloud)
- 🌐 [https://trustpin.cloud](https://trustpin.cloud)
- 📋 [GitHub Issues](https://github.com/trustpin-cloud/swift.sdk/issues)

---

*Built with ❤️ by the TrustPin team*
