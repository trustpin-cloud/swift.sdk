// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "TrustPinKit",
    platforms: [
        .iOS(.v15),
        .macOS(.v13),
        .macCatalyst(.v15),
        .watchOS(.v9),
        .tvOS(.v15),
        .visionOS(.v2)
    ],
    products: [
        .library(
            name: "TrustPinKit",
            targets: ["TrustPinKit"]
        ),
        .library(
            name: "TrustPinKitAlamofire",
            targets: ["TrustPinKitAlamofire"]
        ),
        .library(
            name: "TrustPinAttestKit",
            targets: ["TrustPinAttestKit", "TrustPinKit"]
        ),
    ],
    dependencies: [
        // 5.10.0 introduced the `@Sendable` RequestAdapter completion the
        // attestation adapter implements (spec 009); 5.9 cannot compile it.
        .package(url: "https://github.com/Alamofire/Alamofire.git", from: "5.10.0")
    ],
    targets: [
        .binaryTarget(
            name: "TrustPinKit",
            url: "https://github.com/trustpin-cloud/swift.sdk/releases/download/9.0.0/TrustPinKit-9.0.0.xcframework.zip",
            checksum: "e61e0d8cb06fca22ad20151e06c2cc0bae35f6d8e470c25e3a4eb4a55ca94a22"
        ),
        .target(
            name: "TrustPinKitAlamofire",
            dependencies: [
                "TrustPinKit",
                .product(name: "Alamofire", package: "Alamofire")
            ],
            path: "Sources/TrustPinKitAlamofire"
        ),
        .binaryTarget(
            name: "TrustPinAttestKit",
            url: "https://github.com/trustpin-cloud/swift.sdk/releases/download/9.0.0/TrustPinAttestKit-9.0.0.xcframework.zip",
            checksum: "820438ce292a55e8170ea7c6ef2863b50ba6b9f854246857ccb2acb781db5883"
        )
    ]
)
