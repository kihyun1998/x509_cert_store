# public-api

## What it is
The consumer contract: `X509CertStore.addCertificate`, the sealed
`X509Result` it returns, `X509CertStore.containsCertificate` and the sealed
`X509Lookup` it returns, and the three enums that parameterize and categorize
them. Everything exported from `package:x509_cert_store/x509_cert_store.dart`.

## Governing decisions
- [ADR-0001](../../adr/0001-sealed-result-type-with-categorical-error-codes.md) — the sealed `X509Success | X509Failure` result, the five categories, `nativeCode` only for `unknown`, and hard breaking changes under semver with `MIGRATION.md`.

## Design model
From ADR-0001 and the source:
- `addCertificate` is total: every path returns an `X509Result`. Invalid
  base64, empty input, undecodable PEM and DER that does not parse as a
  certificate return `invalidFormat` before the backend is reached (see
  [input-normalization](input-normalization.md)); anything the backend throws
  becomes `unknown` with no `nativeCode` (`_unexpected`, called from each
  method's `catch`).
- `containsCertificate` (#53) is total the same way and shares the same
  input path, so invalid input returns the same `X509Failure` as
  `addCertificate`. `X509Lookup` is `X509Present | X509Absent | X509Failure`:
  `X509Failure` extends `X509Result` and implements `X509Lookup`, so a
  failure is one class with one set of categories for both calls, and
  absent never stands for "could not look". Present means a byte-identical
  DER encoding is in the store, bytes after the certificate ignored on both
  platforms (the #53 follow-up, 3c82d3b); trust is not judged.
- `X509StoreName.getString` (`ROOT`/`MY`) is a wincrypt store name; only the
  Windows backend reads it. macOS reads the enum value itself, to choose a
  trust mechanism.
- `X509AddType.getCode` returns wincrypt `CERT_STORE_ADD_*` numbers, which
  both backends consume — see
  [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md).
- Doc-comments here ship verbatim as the pub.dev API docs.

Input: `certificateBase64` is a caller string with no size bound; it is
decoded whole in memory.

## Code
- `lib/x509_cert_store.dart` — the barrel: `export` directives only.
- `lib/src/x509_cert_store.dart` — `X509CertStore`, `X509CertStore.withBackend`, `X509CertStore.addCertificate`, `X509CertStore.containsCertificate`, `_unexpected`.
- `lib/src/x509_res_result.dart` — `X509Result`, `X509Success`, `X509Failure`, `X509Lookup`, `X509Present`, `X509Absent`.
- `lib/src/x509_store_enums.dart` — `X509StoreName.getString`, `X509ErrorCode`, `X509AddType.getCode`.

## Reference behaviour
**None.**

## Cross-cutting invariants
- [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md)
- [failure category parity](../invariant/failure-category-parity.md)

## Blast radius
- [input-normalization](input-normalization.md) — the `invalidFormat` cases this API promises are decided there.
- [backend-seam](backend-seam.md) — parameters are forwarded unchanged, so a new parameter or enum value has to cross the interface.
- [windows-store](windows-store.md) — it interprets `getString` and `getCode` as wincrypt values.
- [macos-keychain](macos-keychain.md) — it re-implements what each `getCode` value means.
- [release](release.md) — README, `MIGRATION.md` and `CHANGELOG.md` describe this surface, and an API change is a semver decision.
- [example-app](example-app.md) — it pattern-matches `X509Result` and lists every enum value in its UI.

## Known holes / open
- `X509AddType.addNewer`'s doc-comment says a not-newer certificate "succeeds"; on Windows it returns `alreadyExist` — undecided, see [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md).
- No bound on the size of `certificateBase64`.
