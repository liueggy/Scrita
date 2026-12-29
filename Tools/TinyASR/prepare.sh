#!/bin/bash
# Build only the recognizer. Models are installed by the user, never by CI.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
revision=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
rust=1.101.0
out="$root/Vendor/TinyASR.xcframework"
work="$root/build/tinyasr"
stamp="$work/built"
headers="$root/Tools/TinyASR/Headers"
fingerprint="$(shasum -a 256 "$0" "$headers"/* | shasum -a 256 | cut -d' ' -f1)"
if [[ -s "$out/Info.plist" && -f "$stamp" && "$(cat "$stamp")" == "$fingerprint" ]]; then
    exit 0
fi

command -v rustup >/dev/null || { echo 'TinyASR needs rustup. Install it from https://rustup.rs/ and rerun xcodegen generate.' >&2; exit 1; }
command -v xcodebuild >/dev/null || { echo 'TinyASR packaging requires Xcode.' >&2; exit 1; }
mkdir -p "$work" "$root/Vendor"
if ! rustup run "$rust" rustc --version >/dev/null 2>&1; then
    rustup toolchain install "$rust" --profile minimal
fi
targets=(aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios)
rustup target add --toolchain "$rust" "${targets[@]}"

# Fetch the pinned source tree without the repository's large model collection.
source_dir="$work/source-$revision"
if [[ ! -d "$source_dir/.git" ]]; then git init -q "$source_dir"; fi
git -C "$source_dir" config remote.origin.url https://github.com/dkaraush/tinyasr.git
git -C "$source_dir" config remote.origin.promisor true
git -C "$source_dir" config remote.origin.partialclonefilter blob:none
if ! git -C "$source_dir" rev-parse --verify --quiet HEAD | grep -qx "$revision"; then
    git -C "$source_dir" fetch --no-tags --depth=1 --filter=blob:none origin "$revision"
    git -C "$source_dir" sparse-checkout set --no-cone '/Cargo.toml' '/LICENSE' '/README.md' '/include/' '/src/'
    git -C "$source_dir" checkout -q --detach "$revision"
fi
test "$(git -C "$source_dir" rev-parse HEAD)" = "$revision"
export IPHONEOS_DEPLOYMENT_TARGET=17.0
for target in "${targets[@]}"; do
    rustup run "$rust" cargo build --offline --release --features c-api \
        --manifest-path "$source_dir/Cargo.toml" --target "$target" --target-dir "$work/target"
done
mkdir -p "$work/Headers" "$work/simulator"
cp "$source_dir/include/tinyasr.h" "$headers/"* "$work/Headers/"
xcrun lipo -create "$work/target/aarch64-apple-ios-sim/release/libtinyasr.a" \
    "$work/target/x86_64-apple-ios/release/libtinyasr.a" -output "$work/simulator/libtinyasr.a"
new="$(mktemp -d "$work/package.XXXXXX")"
trap 'rm -r -- "$new"' EXIT
xcodebuild -create-xcframework \
    -library "$work/target/aarch64-apple-ios/release/libtinyasr.a" -headers "$work/Headers" \
    -library "$work/simulator/libtinyasr.a" -headers "$work/Headers" \
    -output "$new/TinyASR.xcframework"
test -s "$new/TinyASR.xcframework/Info.plist"
if [[ -d "$out" ]]; then mv "$out" "$new/previous.xcframework"; fi
mv "$new/TinyASR.xcframework" "$out"
printf '%s\n' "$fingerprint" > "$stamp"
