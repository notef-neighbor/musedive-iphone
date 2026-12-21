#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
xcrun --sdk iphoneos swiftc -typecheck -application-extension -target arm64-apple-ios18.0 \
    Sources/Device/ReplayChannel.swift BroadcastExtension/SampleHandler.swift
xcrun --sdk macosx swiftc -parse-as-library Sources/Device/Replay{Channel,Receiver}.swift Scripts/ReplaySmoke.swift -o "$out/replay"
"$out/replay"
