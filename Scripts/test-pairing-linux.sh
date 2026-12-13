#!/usr/bin/env bash
# Build the portable pairing primitives with Apple's Swift Crypto on Linux.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/workspace/.swift-spin/usr/bin:$PATH"
base=${SPIN_BUILD_ROOT:-/workspace/.spin-pairing}
export HOME="$base/home" CLANG_MODULE_CACHE_PATH="$base/cache"
mkdir -p "$HOME" "$base/Sources/TVPairCore" "$base/Tests/TVPairCoreTests"
cp Packages/TVPairCore/Sources/TVPairCore/{Models,OPACK,PairingCrypto}.swift "$base/Sources/TVPairCore/"
cp Packages/TVPairCore/Tests/TVPairCoreTests/AuthenticationTests.swift "$base/Tests/TVPairCoreTests/"
cp Tests/PairingLinux.resolved "$base/Package.resolved"
cat >"$base/Package.swift" <<'SWIFT'
// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PairTests", dependencies: [
    .package(url: "https://github.com/attaswift/BigInt.git", exact: "5.7.0"),
    .package(url: "https://github.com/apple/swift-crypto.git", exact: "3.12.3")
], targets: [
    .target(name: "TVPairCore", dependencies: ["BigInt", .product(name: "Crypto", package: "swift-crypto")]),
    .testTarget(name: "TVPairCoreTests", dependencies: ["TVPairCore"])
])
SWIFT
cd "$base"
swift test --force-resolved-versions --jobs 4 --cache-path "$base/pm-cache" --security-path "$base/security" --config-path "$base/config" --filter AuthenticationTests
