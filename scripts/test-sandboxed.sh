#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
configuration=debug
while [[ $# -gt 0 ]]; do
    case "$1" in
        -c|--configuration)
            if [[ $# -lt 2 || ( "$2" != debug && "$2" != release ) ]]; then
                echo "Expected debug or release after $1" >&2
                exit 2
            fi
            configuration="$2"
            shift 2
            ;;
        *)
            echo "Usage: $0 [-c debug|release]" >&2
            exit 2
            ;;
    esac
done

cd "$repository_root"
if [[ "$(uname -s)" != Darwin ]]; then
    exec swift test -c "$configuration"
fi

if [[ ! -x /usr/bin/sandbox-exec ]]; then
    echo "macOS tests require /usr/bin/sandbox-exec; refusing to run without filesystem isolation." >&2
    exit 1
fi

# Build outside the runtime sandbox: SwiftPM and the compiler use their own caches.
swift build --build-tests -c "$configuration"
binary_directory="$(swift build -c "$configuration" --show-bin-path)"
# Swift 6.4 builds one bundle per test target.
test_bundles=()
for target in CabinetTests CabinetZipTests; do
    test_bundle="$binary_directory/$target.xctest/Contents/MacOS/$target"
    if [[ ! -f "$test_bundle" ]]; then
        echo "Expected Swift Testing bundle was not generated: $test_bundle" >&2
        exit 1
    fi
    test_bundles+=("$test_bundle")
done

swift_binary="$(xcrun --find swift)"
testing_helper="$(dirname "$swift_binary")/../libexec/swift/pm/swiftpm-testing-helper"
if [[ ! -x "$testing_helper" ]]; then
    echo "SwiftPM testing helper was not found: $testing_helper" >&2
    exit 1
fi

sandbox_parent="$repository_root/.build/test-sandboxes"
mkdir -p "$sandbox_parent"
sandbox_parent="$(cd "$sandbox_parent" && pwd -P)"
test_root="$(mktemp -d "$sandbox_parent/run.XXXXXX")"
probe_path="$test_root-denied-probe"
cleanup() {
    rm -rf "$test_root"
    rm -f "$probe_path"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Reads and runtime services stay available. Every filesystem write by the test
# process (including subprocesses) must remain in its fresh owned root.
profile='(version 1)
(allow default)
(deny file-write*)
(allow file-write* (subpath (param "TEST_ROOT")))
(allow file-write* (literal "/dev/null"))'

# Probe only an owned sibling path; unexpected write access fails closed.
if /usr/bin/sandbox-exec -D "TEST_ROOT=$test_root" -p "$profile" \
    /usr/bin/touch "$probe_path" 2>/dev/null; then
    echo "Sandbox unexpectedly allowed a write outside its test root." >&2
    exit 1
fi

platform_developer_directory="$(xcrun --sdk macosx --show-sdk-platform-path)/Developer"
for test_bundle in "${test_bundles[@]}"; do
    /usr/bin/sandbox-exec -D "TEST_ROOT=$test_root" -p "$profile" \
        /usr/bin/env "CABINET_TEST_ROOT=$test_root" "TMPDIR=$test_root/" \
        "DYLD_FRAMEWORK_PATH=$platform_developer_directory/Library/Frameworks" \
        "DYLD_LIBRARY_PATH=$platform_developer_directory/usr/lib" \
        "$testing_helper" --test-bundle-path "$test_bundle" --testing-library swift-testing
done
