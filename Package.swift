// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "DDSKit",
    platforms: [.iOS(.v16), .macCatalyst(.v16)],
    products: [
        .library(name: "DDSKit", targets: ["DDSKit"]),
    ],
    targets: [
        .target(
            name: "CDDS",
            path: "Sources/CDDS",
            publicHeadersPath: "include",
            cSettings: [
                .define("DDS_THREADS_GCD"),
                .define("DLLEXPORT", to: ""),
                .define("STDCALL", to: ""),
                .headerSearchPath("src")
            ],
            cxxSettings: [
                .define("DDS_THREADS_GCD"),
                .headerSearchPath("src")
            ]
        ),
        .target(
            name: "DDSKit",
            dependencies: ["CDDS"],
            path: "Sources/DDSKit"
        ),
        .testTarget(
            name: "DDSKitTests",
            dependencies: ["DDSKit"],
            path: "Tests/DDSKitTests"
        )
    ],
    cxxLanguageStandard: .cxx17
)
