# macos-keychain

## What it is
Adding a certificate to the macOS keychain, and looking one up there, through
the Security framework over `dart:ffi`: re-implementing the add dispositions wincrypt provides natively,
keeping CoreFoundation object lifetimes right, and turning an `OSStatus` into
an **Error category**.

## Governing decisions
- [ADR-0001](../../adr/0001-sealed-result-type-with-categorical-error-codes.md), amendment for v3.0.0 — the `OSStatus` → `X509ErrorCode` mapping lives here.

## Design model
From the source:
- Runs on a worker isolate (`MacOsCertStore.addCertificate`, `Isolate.run`),
  because the add can raise an authorization prompt.
- Input is rejected as `invalidFormat` twice before any keychain call: by
  `CertificateFields.parse`, then by `secCertificateCreateWithData` returning
  null. The public API already ran the same `parse` (see
  [input-normalization](input-normalization.md)), so the first is defence in
  depth.
- The incumbent is found by `_findByIdentity`: every certificate
  `SecItemCopyMatching` returns (`kSecMatchLimitAll`, no keychain
  restriction) is copied out and parsed, and the first (issuer, serial) match
  wins. Any non-success status is treated as "none found". The walk itself is
  `_findCertificate`, which returns the search's status beside the match.
- The lookup (`MacOsCertStore.containsCertificate`, #53) runs
  `_containsCertificateSync` on a worker isolate. It builds the certificate
  with `secCertificateCreateWithData`, as the add does, and returns
  `_invalidCertificate` (`invalidFormat`, the add's message) when that
  returns null, before any keychain call. It then compares each keychain
  certificate's DER (`_derOf`) byte for byte with `_derOf` of the
  certificate it built, not with the caller's buffer:
  `SecCertificateParse` sets the certificate's length to the top-level
  element's, and `SecCertificateCopyData` returns "the _parsed_ cert, not
  all the data that was input" (`apple-oss-distributions/Security`
  `OSX/sec/Security/SecCertificate.c`, lines 1762 and 2087-2088, main at
  `db15acbe`, read 2026-12-09). So a certificate followed by extra bytes,
  which the add accepts, is found after it was added, as on Windows. A
  match is present; `errSecSuccess` with no match, or `errSecItemNotFound`, is absent;
  any other status goes through `failureFromOSStatus`. `storeName` is not
  read: both names search the same keychains, as both add to the same one.
  Only certificate references and their data are asked for.
- The lookup sets no `kSecUseAuthenticationUI`. `SecItem.h` says
  `kSecUseNoAuthenticationUI` "only applies to items stored in the Data
  Protection keychain. Legacy keychain items will still activate UI if
  needed", and marks `kSecUseAuthenticationUIFail` deprecated since macOS
  10.16; `kSecUseAuthenticationUISkip` would skip items silently and so
  report absent for an item it could not read
  (`apple-oss-distributions/Security` `keychain/headers/SecItem.h`, main,
  read 2026-12-09). Whether the lookup can raise a prompt, such as for a
  locked keychain, is measured only by the macOS CI job, which runs it with
  no one to answer one.
- A certificate only in `/Library/Keychains/System.keychain`, added there
  with `sudo security add-certificates`, is present under both store names
  (story 16 of #53; run 48222214670, macos-latest, 2026-12-09, see [verification](verification.md)).
- Dispositions: `addNew` with an incumbent → `alreadyExist`; `addNewer` → no
  change and success unless strictly newer by `notBefore`, else delete then
  add; `addReplaceExisting` → delete then add. See
  [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md).
- The add carries no `kSecUseKeychain`, so both `X509StoreName` values land in
  the default keychain (the `MacOsCertStore` doc-comment; README "Platform-specific Behavior").
- Lifetimes: a candidate is `cfRetain`ed before its `CFArray` is released;
  every CF object is released on all paths.
- A CoreFoundation allocation that returns NULL (`_createData`,
  `_createDictionary`, through `_allocated`; the lookup's copy of its built
  certificate's data, through `_allocationFailed`) throws a `StateError`, as
  `calloc` does; it leaves `Isolate.run` and becomes `unknown` with no
  `nativeCode` in `_unexpected` (`lib/src/x509_cert_store.dart`), the category a
  failed allocation gets on Windows (#38).
- Mapping (`_categoryFromOSStatus`): `errSecDuplicateItem` → `alreadyExist`,
  `errSecUserCanceled` → `canceled`, `errSecAuthFailed` → `accessDenied`,
  `errSecDecode` → `invalidFormat`, else `unknown` with `nativeCode`.

Input: `_findCertificate` walks every certificate in the keychain search list
on each add and each lookup, copying each one's DER (and parsing it, for an
add); nothing bounds that count.

## Code
- `lib/src/macos/macos_cert_store.dart` — `MacOsCertStore.addCertificate`, `MacOsCertStore.containsCertificate`, `_addCertificateSync`, `_containsCertificateSync`, `_invalidCertificate`, `_findCertificate`, `_derOf`, `_certStoreAddNew`, `_certStoreAddReplaceExisting`, `_certStoreAddNewer`, `_createCertificate`, `_findByIdentity`, `_fieldsOf`, `_addCertificate`, `_deleteCertificate`, `_createDictionary`, `_allocated`, `_allocationFailed`, `failureFromOSStatus`, `_categoryFromOSStatus`.
- `lib/src/macos/security.dart` — `secCertificateCreateWithData`, `secCertificateCopyData`, `secItemAdd`, `secItemCopyMatching`, `secItemDelete`, the `kSec*` constants, the `errSec*` values.
- `lib/src/macos/core_foundation.dart` — `cfConstant`, `cfRelease`, `cfRetain`, `cfDataCreate`, `cfDictionaryCreate`, `cfArrayGetCount`, `cfArrayGetValueAtIndex`, `kCFTypeDictionaryKeyCallBacks`, `kCFBooleanTrue`.

## Reference behaviour
- `apple-oss-distributions/Security` — `SecItem.h` for the query keys, `SecBase.h` for the `errSec*` values, which the documentation site does not list, and `OSX/sec/Security/SecCertificate.c` for what `SecCertificateParse` keeps of the input and `SecCertificateCopyData` returns. Binding. See [`docs/agents/thegraph.md`](../../agents/thegraph.md).

## Cross-cutting invariants
- [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md)
- [failure category parity](../invariant/failure-category-parity.md)

## Blast radius
- [input-normalization](input-normalization.md) — the input reaching this backend has already passed `CertificateFields.parse`.
- [certificate-fields](certificate-fields.md) — identity and `notBefore` come from there; a parse change changes which branch runs.
- [macos-trust](macos-trust.md) — it runs only after this returns `X509Success`, against the certificate just added.
- [windows-store](windows-store.md) — the outcome of every disposition, and every category, has to match.
- [verification](verification.md) — this code runs only on the macOS CI job: the addition up to symbol resolution, the lookup and an `addNew` into the default keychain through the real-store test.

## Known holes / open
- Delete-then-add is not atomic: if `secItemAdd` fails after `_deleteCertificate` succeeded, the incumbent is gone.
- `todo.md` (2025-08-28, before 3.0.0) records that `replace` does not add when the certificate is in root and not in my. Its platform and whether it still reproduces are unknown (maintainer, 2026-10-23). A candidate here: the incumbent search spans every keychain, the add targets the default one.
- The addition's incumbent search still reads every `SecItemCopyMatching` failure as "none found"; only the lookup tells `errSecItemNotFound` from a failure.
- No bound on the number of keychain certificates parsed per add.
