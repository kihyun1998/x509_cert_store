# bindings resolve up front

## The fact
Every Windows binding the package calls is resolved before its first real
call, by construction: a binding is a field of a group class
(`WincryptBindings`, `RootConfirmationBindings`) whose constructor looks up
every member, and the backends call a binding only through an instance of its
group. Declaring a binding is the same act as putting it in the set resolved
up front; there is no list to keep in step.

## Why it is cross-cutting
Resolving a binding runs `LoadLibrary` / `GetProcAddress`, which succeed and
reset the thread-local Win32 last error. A binding resolved on its first call,
right after a failing wincrypt call, erases the error that call set, and the
failure is reported as `unknown` with `nativeCode: 0`
([windows-store](../territory/windows-store.md)). Every site that declares a binding and every site that calls one
shares that assumption. Before #54 two hand-kept lists said which bindings
resolved up front, and nothing tied a declaration to its list: removing
`certFindCertificateInStore` from the wincrypt list left the symbol test
green (#53, 2026-12-09).

The two groups are separate on purpose: a watch symbol that fails to resolve
may only switch the **Root confirmation** watch off, never fail a store
operation (#52).

## Territories it holds in
- [windows-store](../territory/windows-store.md) — `crypt32.dart — WincryptBindings`, `ensureBindingsResolved`; `user32.dart — RootConfirmationBindings`; `windows_cert_store.dart — _withStoreAndCertificate` and `root_confirmation.dart — startRootConfirmationWatch` take their calls from an instance.
- [verification](../territory/verification.md) — `test/windows_ffi_symbols_test.dart` constructs both groups.

## What a violation looks like
A Windows binding declared outside a group (a top-level `final`, or a `late`
field of a group) and called from a backend. If that binding is `GetLastError`,
or is first called right before it after a failure, a failure is reported as
`unknown` with `nativeCode: 0`; [verification](../territory/verification.md)
records the last-error test failing that way with `getLastError` made a
`late` field. A binding outside a group is also missed by the symbol test, so a
misspelled symbol reaches a user's machine.

**Not present at the commit that made the groups (#54).**

## Discovery history
- The last-error clobber itself: every Windows failure collapsed into
  `unknown` with `nativeCode: 0` until `ensureBindingsResolved` resolved the
  bindings up front (CI runs 40080585761 and 40066712623, 2026-10-24).
- During #53, a binding left out of the wincrypt list stayed green in the
  symbol test; #54 replaced the lists with the groups (maintainer's choice at
  triage, over a check that reads the binding files).

## Where it will recur
A new Windows FFI call: declare it as a field of the group whose calls it
joins, look it up in that group's constructor, and call it through the
group's instance. A call the watch makes goes in `RootConfirmationBindings`,
never in `WincryptBindings`. The macOS bindings are outside this: `OSStatus`
is a return value, not thread-local state.
