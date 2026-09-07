# Contributing

Use Swift 6.3 or later. Run `make setup` once to install the pinned Mint tools,
Homebrew dependencies, and lefthook hooks. `make format`, `make format-check`,
and `make lint` use the shared repository conventions.

Run `make test` for the host platform. `make test-ios` runs the iOS simulator;
other Apple platform targets and `make test-linux` are available in the Makefile.
Linux testing requires Docker. Override simulator destinations when needed.

On macOS, `make test` builds outside the sandbox and then runs the compiled Swift
Testing executable with `sandbox-exec`. Filesystem writes are restricted to a
fresh directory under `.build/test-sandboxes` and `/dev/null`; `TMPDIR` points
inside that directory, which is removed when the runner exits. Test fixture
helpers use the explicit `CABINET_TEST_ROOT` environment variable because
Foundation may select the system temporary directory despite `TMPDIR`. The runner fails
if `sandbox-exec` is unavailable. Use `make test CONFIGURATION=release` for release
tests. Simulator and Linux tests use the same owned fixtures without this macOS
process sandbox.

Every filesystem test must create a unique, owned sandbox under the temporary
directory and remove it on both success and failure. Never use real Documents,
Caches, Application Support, or home directories as test fixtures. Symlink tests
must keep both the link and its target within the test-owned sandbox. Do not
follow or delete arbitrary paths to test protection behavior.

The library performs synchronous filesystem I/O; tests should not assume that
Sendable values synchronize concurrent writers or that filesystem metadata is
identical on every platform.

`make documentation` builds both DocC archives. Website guides live under
`Documentation/Site/`; the sibling `docs` repository builds the shared website.
