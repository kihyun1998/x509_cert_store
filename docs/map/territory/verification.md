# verification

## What it is
What proves a change works before it ships: the Dart test suite, the
per-platform FFI symbol tests, and the three CI jobs that run them.

## Governing decisions
- [ADR-0002](../../adr/0002-the-test-suite-stops-at-the-backend-seam.md) — the suite stops at the backend seam, and what a green run therefore does not prove.

## Design model
From the source and ADR-0002:
- `test/x509_cert_store_test.dart` drives `X509CertStore.withBackend` with a
  fake; it proves normalization, the structure check and pass-through, never a
  platform mapping.
- `test/failure_category_parity_test.dart` drives `failureFromWinError` and
  `failureFromOSStatus` (`@visibleForTesting`) from one table of conditions on
  every host, fails while a category other than `unknown` has no row, and
  checks each Windows `CRYPT_E_ASN1_*` value against the input/non-input
  split.
- `test/windows_ffi_symbols_test.dart` and `test/macos_ffi_symbols_test.dart`
  (`@TestOn`) resolve every binding. Windows constructs `WincryptBindings`
  and `RootConfirmationBindings` (see [windows-store](windows-store.md)),
  each of which looks up every member it declares, and calls `GetLastError`;
  macOS lists its bindings by hand. A missing symbol is otherwise a runtime failure on a
  user's machine. The Windows test was seen failing on CI with a misspelled
  `CertCloseStore` (#36, 2026-10-24), and locally with
  `CertFindCertificateInStore` misspelled (the wincrypt test) and with
  `SetWindowPos` misspelled (the watch test only) (#54, 2026-12-09).
- The Windows last-error test (`a failed wincrypt call reports a non-zero
  Win32 error`) fails with the `ensureBindingsResolved()` call removed, on
  `windows-latest` (CI run 40080585761, 2026-10-24). What closes the window
  was the `getLastError()` call inside it: with only its read of the binding
  list removed, the test stayed green (run 40066712623). Since #54 the
  bindings are fields of `WincryptBindings`, resolved when it is constructed,
  and the backend can reach them only through `ensureBindingsResolved`, so
  the call cannot be removed alone. With the `getLastError()` call inside it
  removed, the test stays green; with `getLastError` also made a `late`
  field, resolved on its first call, it fails with `0` (2026-12-09, local,
  Windows 11 10.0.26300).
- `test/root_confirmation_test.dart` drives `addWhileWatching` with fake
  additions and watches on every host: a watch that throws at its start or
  in a look, ends on a look, or has no owner leaves the addition's result or
  error as it was, and the watch starts before the addition and stops when it
  completes. Each of these assertions was seen failing with its guard
  removed (2026-12-08, local). Its Windows-only group calls
  `startRootConfirmationWatch` in the test process:
  - `a process with no window of its own starts no watch`; with the process
    check removed from either owner rule it fails locally, where the
    foreground window is another process's, but would not catch that on a
    runner with no foreground window.
  - It creates offscreen, non-activating `Static` windows standing in for
    the app window and `WC_DIALOG` windows standing in for the **Root
    confirmation**, all destroyed in the same synchronous test body, since a
    window belongs to the thread that made it. A window passed as the console
    window is never the owner; a look re-owns a new unowned dialog to the app
    window; it skips a new dialog that already has an owner, leaving that
    owner as it was.
  Each was seen failing with its guard removed (2026-12-08, local, Windows 11
  10.0.26300): the console exclusion in the top-level-window rule, the
  owned-dialog skip, the `SetWindowLongPtrW` call, and the start's `catch`.
  With `GetConsoleWindow` misspelled, the last-error test
  (`a failed wincrypt call reports a non-zero Win32 error`, a real addition
  to `MY`) still passed; the two watch symbol tests and the four Windows tests in
  `root_confirmation_test.dart` failed (2026-12-09, local, with the bindings
  still in lists). With `SetWindowPos` misspelled in
  `RootConfirmationBindings` (#54, 2026-12-09, local), the watch symbol test
  failed and the wincrypt symbol test, the last-error test and the real-store
  tests passed; a throwaway probe in the run folder saw
  `startRootConfirmationWatch` throw `ArgumentError` and `addWhileWatching`
  return the addition's `X509Success`. No test makes the watch's own start fail inside a real addition;
  that guard is held by the host tests on `addWhileWatching`.
- The **Root confirmation** itself is checked by hand, since no CI job can
  raise or answer it. On a Windows desktop, in a Flutter app on this package
  with its window in front, add a fresh self-signed certificate to `ROOT`;
  the confirmation must end up above the app window, stay above it after the
  app window is clicked again, and answering No must return `canceled` with
  nothing left in `certutil -user -store Root`. Record the date and the
  Windows build here. Run 2026-12-09, Windows 11 10.0.26300, a throwaway
  Flutter 3.41.9 release app adding a fresh self-signed certificate, with
  `SetForegroundWindow` on the app window standing in for the click: at
  `bbcd866` the confirmation's owner (`GetWindow(GW_OWNER)`) was the app
  window, it was foreground and above the app when it opened, and still above
  the app with the app foreground; answering No (`WM_COMMAND IDNO`) returned
  `canceled` and `certutil -user -store Root` did not find the certificate.
  The same app against `a7cb24d` showed owner 0, and the confirmation also
  stayed above the app in that run, as in #52's run 1.
- `test/x509_cert_store_test.dart` drives `containsCertificate` through the
  fake as well (#53): each invalid input gives the same failure as
  `addCertificate` with neither backend method called, PEM reaches the
  backend as DER with the store, each outcome and a throw come back as they
  should, and `UnsupportedBackend` answers as it does for an addition. Each
  was seen failing with its line changed (2026-12-09, local).
- `test/real_store_lookup_test.dart` (`@TestOn('windows || mac-os')`) runs
  only where `X509_CERT_STORE_REAL_STORE_TESTS` is `1`, which the Windows and
  macOS jobs set and a local `dart test` does not
  ([ADR-0002](../../adr/0002-the-test-suite-stops-at-the-backend-seam.md),
  amendment). It adds `certificateOneBase64` to `MY` with `addNew`, looks up
  it (present), the same certificate followed by three zero bytes
  (present, the bytes `addCertificate` ignores), `certificateTwoBase64` (same subject, never added: absent)
  and `certificateOneTwinBase64` (same issuer and serial, another key:
  absent), then, only when it added the fixture itself, removes it by
  thumbprint (`certutil -user -delstore` or `security delete-certificate -Z`)
  and checks it absent. An addition that fails, such as a keychain prompt or
  refusal, fails the group with the failure in its message; a prompt left
  unanswered fails it at the test timeout. On Windows (2026-12-09, local,
  10.0.26300) each assertion was seen failing: `CRYPT_E_NOT_FOUND` mapped to
  present reddened the absent cases and the cleanup check;
  `CERT_FIND_SUBJECT_CERT` in place of `CERT_FIND_EXISTING` reddened only the
  twin case; a misspelled `CertFindCertificateInStore` reddened every case,
  also when the binding was left out of the wincrypt list, which the symbol
  test did not catch before #54; returning absent when the context's
  `cbCertEncoded` differed from the caller's buffer length, the comparison
  the macOS lookup made before it built the certificate first, reddened only
  the extra-bytes case. On macOS (CI run 48204245390, 2026-12-09) all four
  cases passed with no keychain prompt.
  A second group, macOS only and run only where
  `X509_CERT_STORE_SYSTEM_KEYCHAIN_TESTS` is also `1` (the macOS job sets
  it), adds `certificateTwoBase64` to `/Library/Keychains/System.keychain`
  with `sudo -n security add-certificates`, looks it up under both store
  names (present) and removes it by SHA-1 with `sudo -n security
  delete-certificate`. It passed on run 48222214670, macos-latest, 2026-12-09; a local run would ask for a
  sudo password, so it fails there rather than prompting.
- `test/pem_test.dart` and `test/certificate_fields_test.dart` exercise pure
  Dart on any host, against `test/fixtures/test_certificates.dart`.
- CI (`.github/workflows/ci.yml`): one job on a bare Dart SDK with no Flutter —
  format, `dart analyze lib test`, `dart test`, and the published-root-documents
  check (see [release](release.md)) — which is what keeps the package
  Dart-only; one Windows and one macOS job, each running `dart test` and then
  `flutter pub get`, `flutter analyze` and `flutter build` on `example/`, where
  a failure of any of the three fails the job, an analyzer info included (#55).
  The Windows example step runs under `shell: bash`, which GitHub runs as
  `bash --noprofile --norc -eo pipefail` (Git Bash on Windows), since its
  default `pwsh` wrapper ends with `exit $LASTEXITCODE` and so exits with the
  last native command's code only: before #55 that step passed on Flutter
  3.50.2 with the analyzer info printed, and only `flutter build` decided it
  (job 147919178495). The same three-command script with the last command a
  succeeding one, after a failing `flutter pub get`, exited 0 under GitHub's
  wrapper with `$ErrorActionPreference = 'stop'` prepended (Windows PowerShell
  5.1; `pwsh` is not installed on the dev host) and 1 under the bash command
  (2026-12-09, local). The example's one deprecated import, and why it is
  ignored rather than moved, is in [example-app](example-app.md).
- The macOS backend runs only on the macOS job; the Windows dev host cannot
  execute it.

## Code
- `test/x509_cert_store_test.dart`, `test/real_store_lookup_test.dart`, `test/failure_category_parity_test.dart`, `test/root_confirmation_test.dart`, `test/pem_test.dart`, `test/certificate_fields_test.dart`, `test/windows_ffi_symbols_test.dart`, `test/macos_ffi_symbols_test.dart`, `test/fixtures/test_certificates.dart`.
- `.github/workflows/ci.yml` — jobs `analyze-and-test`, `windows`, `macos`; the last two set `X509_CERT_STORE_REAL_STORE_TESTS`, and `macos` also `X509_CERT_STORE_SYSTEM_KEYCHAIN_TESTS`.

## Reference behaviour
**None.**

## Cross-cutting invariants
- [failure category parity](../invariant/failure-category-parity.md)
- [bindings resolve up front](../invariant/windows-bindings-resolve-up-front.md)

## Blast radius
- [windows-store](windows-store.md) — its symbol test constructs `WincryptBindings` and `RootConfirmationBindings`, and the parity test calls `failureFromWinError`, from there.
- [macos-keychain](macos-keychain.md) — its symbol test repeats the Security and CoreFoundation bindings by hand, and the two drift apart silently; the parity test calls `failureFromOSStatus`.
- [backend-seam](backend-seam.md) — the fake backend is only as faithful as the interface it implements.
- [release](release.md) — the no-Flutter job is the gate behind the "Dart-only" claim in `pubspec.yaml` and the README.
- [example-app](example-app.md) — the desktop jobs build it, so a public API break fails there too.

## Known holes / open
- Only the lookup and an `addNew` into `MY` reach a certificate store, on CI; `ROOT`, the replace and newer dispositions, trust and every failure category do not. `example/integration_test/` is run by no CI job (ADR-0002).
- [macos-trust](macos-trust.md) is untested.
- That `WindowsCertStore.addCertificate` watches only for `ROOT` is held by reading alone: in a test process `startRootConfirmationWatch` returns null, so the branch has no observable effect there.
- The **Root confirmation** falling behind the app was not reproduced
  without the change in the manual check above (2026-12-09), so that check
  shows the owner being set, not the symptom going away; a real mouse click
  on the app window was not tried.
- The console exclusion in the foreground rule is held by reading alone:
  with `foreground != console` removed, every test stays green (check-it
  proving run, 2026-12-08), since the test process cannot become the
  foreground window.
- The look tests' assertion that the foreground window is unchanged has not
  been seen failing: the test process is not in the foreground, so Windows'
  foreground lock may refuse an activation whatever the look does.
- That `startRootConfirmationWatch` passes `GetConsoleWindow()` as the
  excluded window when no `console` is given is held by reading alone; the
  test passes its stand-in.
