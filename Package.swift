// swift-tools-version: 6.0
import PackageDescription

let package = Package(
	name: "slyed",
	platforms: [.macOS(.v14)],
	products: [
		.executable(name: "slyed", targets: ["slyed"]),
		.executable(name: "slyedapp", targets: ["slyedapp"]),
	],
	dependencies: [
		.package(url: "git@github.com:SlyOtis/slycore.git", from: "1.0.0"),
		.package(url: "https://github.com/ChimeHQ/SwiftTreeSitter", revision: "08ef81eb8620617b55b08868126707ad72bf754f"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-json", from: "0.24.8"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-javascript", exact: "0.23.1"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-typescript", from: "0.23.2"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-go", from: "0.25.0"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-python", exact: "0.23.6"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-rust", from: "0.24.2"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-bash", from: "0.25.1"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-html", from: "0.23.2"),
		.package(url: "https://github.com/tree-sitter/tree-sitter-css", exact: "0.23.2"),
		.package(url: "https://github.com/alex-pinkus/tree-sitter-swift", exact: "0.7.4-with-generated-files"),
		.package(url: "https://github.com/tree-sitter-grammars/tree-sitter-svelte", from: "1.0.2"),
	],
	targets: [
		.target(name: "Core", dependencies: [
			.product(name: "Store", package: "slycore"), .product(name: "Kit", package: "slycore")]),
		.executableTarget(name: "slyed", dependencies: ["Core"]),
		.executableTarget(name: "slyedapp", dependencies: [
			.product(name: "Chrome", package: "slycore"), .product(name: "Store", package: "slycore"),
			"Core", .product(name: "Kit", package: "slycore"), "SwiftTreeSitter",
			.product(name: "TreeSitterJSON", package: "tree-sitter-json"), .product(name: "TreeSitterJavaScript", package: "tree-sitter-javascript"),
			.product(name: "TreeSitterTypeScript", package: "tree-sitter-typescript"), .product(name: "TreeSitterGo", package: "tree-sitter-go"),
			.product(name: "TreeSitterPython", package: "tree-sitter-python"), .product(name: "TreeSitterRust", package: "tree-sitter-rust"),
			.product(name: "TreeSitterBash", package: "tree-sitter-bash"), .product(name: "TreeSitterHTML", package: "tree-sitter-html"),
			.product(name: "TreeSitterCSS", package: "tree-sitter-css"), .product(name: "TreeSitterSwift", package: "tree-sitter-swift"),
			.product(name: "TreeSitterSvelte", package: "tree-sitter-svelte")]),
		.testTarget(name: "CoreTests", dependencies: ["Core",
			.product(name: "Store", package: "slycore"), .product(name: "Kit", package: "slycore"), "slyed"]),
	],
	swiftLanguageModes: [.v5]
)
