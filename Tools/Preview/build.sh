#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
swift build --package-path Packages/ScritaCore
bin=$(swift build --show-bin-path --package-path Packages/ScritaCore)
mkdir -p build
swiftc -I "$bin/Modules" Tools/Preview/main.swift "$bin"/ScritaCore.build/*.o -o build/preview-tool
build/preview-tool
