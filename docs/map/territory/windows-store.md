# windows-store

## What it is
Adding a certificate to a Windows system store, and looking one up there,
through wincrypt over `dart:ffi`, and turning a Win32 failure into an
**Error category**.

## Governing decisions
- [ADR-0001](../../adr/0001-sealed-result-type-with-categorical-error-codes.md), amendment for v3.0.0 — the `DWORD` → `X509ErrorCode` mapping lives here.

## Design model
From the source:
- The whole sequence — open store, create context, add, free — runs on a
  worker isolate (`WindowsCertStore.addCertificate`, `Isolate.run`), because
  adding to `ROOT` raises the **Root confirmation**, which blocks the call;
  declining it surfaces as `ERROR_CANCELLED`.
- The **Root confirmation** is created on that worker's thread, which has no
  window, so it is an unowned top-level `#32770` window. It can open behind
  the app window (#52, maintainer's measurement, Windows 11, 2026-12-08). Of
  three runs, it opened in front in run 1 and stayed above after the app
  window was activated again; it opened behind in runs 2 and 3.
  `SetForegroundWindow(dialog)` raised it, but it fell behind the app again
  on activation (run 2); setting the app window as its owner
  (`SetWindowLongPtr(GWLP_HWNDPARENT)`) and `SetWindowPos(HWND_TOP)`
  raised it and it stayed above (run 3). Why run 1 opened in front and runs 2
  and 3 behind is not explained. A real app's confirmation also sat behind
  its main window for 14 minutes (#52).
- So for `ROOT` only, `addCertificate` runs the addition through
  `addWhileWatching` with `startRootConfirmationWatch` (run 3's mechanism),
  on the caller's isolate. At the start of the call, before the worker is
  spawned, it picks the owner: the foreground window if this process owns it,
  else the first visible top-level window of this process with no owner
  (`GetWindow(GW_OWNER)`); with none, as in a console program, it watches
  nothing. Neither rule takes the console window (`GetConsoleWindow`): a
  console program's own visible conhost window reports the program's PID to
  `GetWindowThreadProcessId`, and without the exclusion such a program
  started the watch (`consolePid` equal to the process id, `watch=true`,
  check-it finding on #52, 2026-12-08). It records the `#32770` top-level windows of this process already
  there. Every 100 ms while the addition runs, it looks for a visible
  `#32770` window of this process that was not there and has no owner yet;
  on the first one it
  sets the owner and raises it with `SetWindowPos(HWND_TOP, SWP_NOSIZE |
  SWP_NOMOVE)`, then stops. It also stops when the addition completes, and
  on the first throw from the start or from a look. The result, or the
  error, is the addition's either way.
- The no-owner condition keeps two `ROOT` additions running at once from
  taking the same confirmation: without it, the second watch re-owned the
  first watch's dialog and stopped, and the second dialog was left alone
  (probe with offscreen `WC_DIALOG` windows standing in for the
  confirmation, 2026-12-08; check-it finding on #52).
- Top-level windows are walked with `FindWindowExW(NULL, after, class,
  NULL)`; the dialogs with the `WC_DIALOG` atom (`MAKEINTATOM(0x8002)`,
  winuser.h 10.0.19041.0). On this dev host the atom walk gave exactly the
  windows whose `GetClassNameW` is `#32770` (10 of 409 top-level windows,
  probe, 2026-12-08, Windows 11 10.0.26300).
- `SetWindowLongPtrW` is looked up as `SetWindowLongW` on
  `Abi.windowsIA32`, since winuser.h defines it so outside `_WIN64`. The
  bindings' C signatures (winuser.h): `HWND GetForegroundWindow(void)`,
  `DWORD GetWindowThreadProcessId(HWND, LPDWORD)`, `HWND FindWindowExW(HWND,
  HWND, LPCWSTR, LPCWSTR)`, `BOOL IsWindowVisible(HWND)`, `HWND
  GetWindow(HWND, UINT)`, `LONG_PTR SetWindowLongPtrW(HWND, int, LONG_PTR)`,
  `BOOL SetWindowPos(HWND, HWND, int, int, int, int, UINT)`; kernel32's
  `DWORD GetCurrentProcessId(void)` and `HWND GetConsoleWindow(void)`.
- The Windows bindings are two groups, each a class whose constructor opens
  its DLLs and looks up every member (#54): `WincryptBindings`
  (`crypt32.dart`), the wincrypt calls the addition and the lookup make and
  `GetLastError`; and `RootConfirmationBindings` (`user32.dart`), the watch's
  user32 calls and kernel32's `GetCurrentProcessId` and `GetConsoleWindow`.
  A binding is a field of a group and is called only through an instance, so
  declaring it is what resolves it up front
  ([bindings resolve up front](../invariant/windows-bindings-resolve-up-front.md)).
  Each group is held in a private lazy top-level `final`, so importing the
  Windows files on macOS opens no DLL.
- The two groups are kept apart. `startRootConfirmationWatch` reads its group
  first, inside `addWhileWatching`'s guard, so a watch symbol that fails to
  resolve ends the watch at its start and the addition goes on as it was
  (measured in [verification](verification.md)). While the watch's
  bindings sat in the wincrypt list during #52, one such symbol failed every
  Windows addition, `MY` included, at `ensureBindingsResolved` (seen with
  `SetWindowPos` misspelled and with `GetConsoleWindow` misspelled as
  `GetConsoleWindowX`, 2026-12-08). The worker calls none of the watch's
  bindings, so the last-error rule below does not need them.
- `ensureBindingsResolved` returns the worker isolate's `WincryptBindings`,
  and `_withStoreAndCertificate` takes every wincrypt call from it, before
  the first real call. Resolving a binding runs `LoadLibrary` /
  `GetProcAddress`, which succeed and reset the thread-local last error, so a
  binding resolved on its first call, right after a failing one, erased the
  error it was meant to report: every failure collapsed into `unknown` with
  `nativeCode: 0`, and `alreadyExist` (`CRYPT_E_EXISTS`), `canceled`
  (`ERROR_CANCELLED`) and `accessDenied` (`ERROR_ACCESS_DENIED`) were
  unreachable. With the bindings warm, the value survives the FFI call
  boundary on both a main and a worker isolate, and `isLeaf` makes no
  difference either way (measured when `ensureBindingsResolved` was written;
  moved here from its doc-comment in #54). macOS needs no equivalent:
  `OSStatus` is a return value, not thread-local state. Constructing the
  group closes the window (measured in [verification](verification.md)).
- `ensureBindingsResolved` still calls `GetLastError` once, to discard the
  loader's value, though with that call removed the last-error test stays
  green (2026-12-09, local). It is kept on purpose (maintainer, 2026-12-09):
  on CI (run 40066712623, 2026-10-24) that call was what closed the
  last-error window, and the removal measurement covers JIT on one failure
  path (`CertCreateCertificateContext`) and one host only; AOT and other
  paths are unmeasured.
- `getLastError` is read immediately after each failing call.
- Opening the store and creating the certificate context are shared by the
  addition and the lookup (`_withStoreAndCertificate`); every handle and
  allocation is released in its `finally`.
- The lookup (`WindowsCertStore.containsCertificate`, #53) runs
  `_containsCertificateSync` on a worker isolate, for every store and with no
  Root confirmation watch: it calls nothing that raises one. It opens the
  store the addition opens (`CertOpenSystemStoreA`, so the current user's
  view), builds the context, and calls `CertFindCertificateInStore` once with
  `CERT_FIND_EXISTING`. A context back is present (and freed); `NULL` with
  `CRYPT_E_NOT_FOUND` is absent; any other error goes through
  `failureFromWinError`.
- `CERT_FIND_EXISTING` is "an exact match of the specified certificate
  context" (learn.microsoft.com, `CertFindCertificateInStore`, read
  2026-12-09); wincrypt.h gives only its value, `13 << 16`. Measured
  (2026-12-09, local, Windows 11 10.0.26300): with `certificateOneBase64` in
  `MY`, `certificateOneTwinBase64` (same issuer, subject and serial, another
  key) was absent; with `CERT_FIND_SUBJECT_CERT` (issuer and serial) in its
  place, the twin was present. A byte comparison of each candidate's
  `pbCertEncoded` was written first and removed: no input reached it, since
  turning it off left every test green.
- The current user's `ROOT` view includes the local machine's Trusted Root
  store (story 13 of #53). Microsoft Time Stamp Root Certificate Authority
  2014 (thumbprint `0119E81BE9A14CD8E22F40AC118C687ECBA3F4D8`), listed under
  `HKLM\SOFTWARE\Microsoft\SystemCertificates\ROOT\Certificates` and under
  none of the user, user-policy, machine-policy or enterprise Root keys, was
  present looked up in `root` and absent in `my` (probe through
  `containsCertificate`, 2026-12-09, Windows 11 10.0.26300.9974). Whether
  the current user's `MY` view includes the machine's `MY` was not measured.
- The store name is `X509StoreName.getString` passed to
  `CertOpenSystemStoreA`; the disposition is `X509AddType.getCode`, passed to
  wincrypt unchanged. `setTrusted` is ignored.
- Mapping (`_categoryFromWinError`): `CRYPT_E_EXISTS` → `alreadyExist`,
  `ERROR_CANCELLED` → `canceled`, `ERROR_ACCESS_DENIED` → `accessDenied`,
  the `CRYPT_E_ASN1_*` values in `cryptEAsn1MalformedInput` → `invalidFormat`,
  anything else → `unknown` with `nativeCode`. The list is the ASN.1 codes
  whose `winerror.h` message (Windows Kits 10.0.26100.0, read on the CI
  runner, 2026-10-24) describes malformed input; `ERROR` (the base),
  `INTERNAL`, `MEMORY`, `OVERFLOW`, `BADPDU`, `BADARGS`, `PDU_TYPE`, `NYI` and
  `EXTENDED` ("skipped unknown extension(s)") describe the call, not the
  input, and stay `unknown`. A fixture with a broken SPKI, signatureAlgorithm
  or signatureValue tag fails `CertCreateCertificateContext` with
  `CRYPT_E_ASN1_BADTAG`; a broken subject tag is accepted by it (#37).

Input: the DER is copied whole into a native buffer; no size bound.

## Code
- `lib/src/windows/windows_cert_store.dart` — `WindowsCertStore.addCertificate`, `WindowsCertStore.containsCertificate`, `_addCertificateSync`, `_containsCertificateSync`, `_withStoreAndCertificate`, `failureFromWinError`, `_categoryFromWinError`.
- `lib/src/windows/root_confirmation.dart` — `addWhileWatching`, `startRootConfirmationWatch`.
- `lib/src/windows/user32.dart` — `RootConfirmationBindings` (`getCurrentProcessId`, `getConsoleWindow`, `getForegroundWindow`, `getWindowThreadProcessId`, `findWindowExW`, `isWindowVisible`, `getWindow`, `setWindowLongPtrW`, `setWindowPos`), `wcDialog`.
- `lib/src/windows/crypt32.dart` — `WincryptBindings` (`certOpenSystemStoreA`, `certCreateCertificateContext`, `certAddCertificateContextToStore`, `certFindCertificateInStore`, `certFreeCertificateContext`, `certCloseStore`, `getLastError`), `ensureBindingsResolved`, `certEncodingTypes`, `certFindExisting`, `cryptENotFound`, `cryptEExists`, `errorCancelled`, `errorAccessDenied`.

## Reference behaviour
- `wincrypt.h` (10.0.19041.0), the `CertAddCertificateContextToStore` comment block — what each `CERT_STORE_ADD_*` disposition does, including `CRYPT_E_EXISTS` for a not-newer `ADD_NEWER`. Binding.
- `SetWindowLongPtrW` (learn.microsoft.com, read 2026-12-08): `GWLP_HWNDPARENT` "Sets a new owner for a top-level window", and "is used to change the owner of a top-level window, not the parent of a child window". "Window Features", *Owned Windows* (same date): "An owned window is always above its owner in the z-order", and "After creating an owned window, an application cannot transfer ownership of the window to another window." No page describes giving an owner to an unowned window another component created on another thread, which is what `startRootConfirmationWatch` does; issue #52's run 3 is the ground for it. Binding.
- "About Window Classes" (same date) lists `#32770`, "The class for a dialog box", among the system classes "available only for use by the system". Informative.

## Cross-cutting invariants
- [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md)
- [failure category parity](../invariant/failure-category-parity.md)
- [bindings resolve up front](../invariant/windows-bindings-resolve-up-front.md)

## Blast radius
- [macos-keychain](macos-keychain.md) — it imitates this platform's disposition outcomes and must categorize the same failures the same way.
- [verification](verification.md) — `test/windows_ffi_symbols_test.dart` constructs `WincryptBindings` and `RootConfirmationBindings`, `test/root_confirmation_test.dart` constructs the latter, and `test/failure_category_parity_test.dart` calls `failureFromWinError`.
- [public-api](public-api.md) — the categories reported here are the documented contract.

## Known holes / open
- Re-owning the **Root confirmation** rests on one measurement (#52, run 3) and on behaviour no Microsoft page describes for this case (above). A later Windows may ignore it; the addition is unaffected either way.
- Any visible, unowned `#32770` window this process opens while a `ROOT` addition runs is taken for the **Root confirmation**, such as a message box the app shows at the same time with no owner.
- A Windows that creates the **Root confirmation** with an owner already would have it skipped; the addition is unaffected.
- No CI job raises the **Root confirmation**; the mechanism is checked by hand (see [verification](verification.md)).
- What `CertCreateCertificateContext` rejects for reasons beyond structure (content of a field, an algorithm) is unmeasured; a code outside `cryptEAsn1MalformedInput` would still be `unknown` — see [failure category parity](../invariant/failure-category-parity.md).
- `addNewer` with a same-age or newer incumbent returns `alreadyExist`; macOS returns success. Undecided (maintainer, 2026-10-23) — see [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md).
