#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
audio_test_dir=$(mktemp -d "${TMPDIR:-/tmp}/grove-audio.XXXXXX")
trap 'rm -rf "$audio_test_dir"' EXIT HUP INT TERM
audio_developer_dir=$(xcode-select -p)
audio_platform_dir="$audio_developer_dir/Platforms/MacOSX.platform/Developer"
if [ ! -d "$audio_platform_dir" ]; then
    echo "Run with DEVELOPER_DIR pointing to an Xcode installation." >&2
    exit 1
fi
xcrun swiftc "${GROVE_AUDIO_OPTIMIZATION:--O}" -swift-version 5 \
    -I "$audio_platform_dir/usr/lib" \
    -F "$audio_platform_dir/Library/Frameworks" \
    -L "$audio_platform_dir/usr/lib" \
    -Xlinker -rpath -Xlinker "$audio_platform_dir/Library/Frameworks" \
    -Xlinker -rpath -Xlinker "$audio_platform_dir/usr/lib" \
    sleeptongshu/GroveNoise.swift \
    sleeptongshu/GroveSoundRenderer.swift \
    sleeptongshuTests/GroveAudioTests.swift \
    scripts/tests/grove-audio/main.swift \
    -o "$audio_test_dir/grove-audio-tests"
"$audio_test_dir/grove-audio-tests" "$@"
