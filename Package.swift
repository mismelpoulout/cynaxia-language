// swift-tools-version:5.9
import PackageDescription

/// CYN — el lenguaje de scripting de Cynaxia Engine, como librería independiente (sin dependencias, sin motor, sin UI).
/// Lexer, parser, comprobador de tipos, formateador e intérprete. Úsala por URL:
///     .package(url: "https://github.com/mismelpoulout/cynaxia-language.git", branch: "main")
let package = Package(
    name: "CYNLanguage",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "CYNLanguage", targets: ["CYNLanguage"])],
    targets: [
        .target(name: "CYNLanguage"),
        .testTarget(name: "CYNLanguageTests", dependencies: ["CYNLanguage"]),
    ]
)
