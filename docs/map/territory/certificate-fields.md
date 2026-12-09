# certificate-fields

## What it is
A deliberately small DER reader and the three certificate fields read with it
— issuer, serial number, `notBefore` — which give the macOS backend its
certificate identity and its "newer" test, and the public API its certificate
structure check.

## Governing decisions
**None.** CHANGELOG 3.0.0 records why the fields are parsed in Dart rather than read through Security APIs; no decision record covers it.

## Design model
From the source:
- `Der.read` and `Der.childrenOf` return `null` instead of throwing, because
  malformed certificates are expected input. They reject indefinite length,
  high-tag-number form, lengths over 4 octets, and any element that overruns
  its buffer or parent.
- `CertificateFields.parse` checks the identifier octet of every element of
  `Certificate` and `TBSCertificate` — the three top-level elements, the six
  required fields, `[1]`/`[2]`/`[3]` only in that order, and two time values
  in `validity` — and reads the content of serial, issuer and `notBefore`
  only. `version` is optional and shifts the field indices by one when
  present. Bytes after the `Certificate` element are ignored, because macOS
  and Windows both accept them (measured with 3 trailing bytes, #37,
  2026-10-24).
- Every certificate in this Mac's `SystemRootCertificates.keychain` (158) and
  login keychain (8) parses (2026-10-24).
- Identity is (issuer, serial): the issuer's full DER encoding and the serial
  INTEGER's content octets, compared byte for byte
  (`CertificateFields.hasSameIdentityAs`, through `Der.bytesEqual`, which
  the macOS lookup also uses to compare whole certificates). It is not RFC name-normalized;
  `MIGRATION.md` names the one case where that differs from 2.x.
- `notBefore` accepts UTCTime and GeneralizedTime ending in `Z` only;
  UTCTime years of 50 and above are 19YY.
- Two callers: `_decode` in `lib/src/x509_cert_store.dart`, which refuses
  what `parse` refuses for both `addCertificate` and `containsCertificate`,
  and the macOS backend (`grep -rn CertificateFields.parse lib`).

Input: bounded by the buffer — every length is checked against it before use.

## Code
- `lib/src/asn1/der.dart` — `DerElement`, `Der.read`, `Der.childrenOf`, `Der.bytesEqual`.
- `lib/src/asn1/certificate_fields.dart` — `CertificateFields.parse`, `CertificateFields.hasSameIdentityAs`, `CertificateFields._parseTime`.

## Reference behaviour
- `wincrypt.h` (10.0.19041.0) — `CertGetSubjectCertificateFromStore` identifies a certificate by Issuer and SerialNumber, the identity this note reproduces for macOS.

## Cross-cutting invariants
- [wincrypt disposition parity](../invariant/wincrypt-disposition-parity.md)

## Blast radius
- [macos-keychain](macos-keychain.md) — identity and `notBefore` decide which disposition branch runs, and `parse` returning `null` is its `invalidFormat`.
- [input-normalization](input-normalization.md) — `_decode` refuses whatever `parse` refuses, for both public methods, on every platform.
- [verification](verification.md) — `test/certificate_fields_test.dart`, and the public API's malformed-DER cases in `test/x509_cert_store_test.dart`, exercise this on every host.

## Known holes / open
- Whether wincrypt compares issuer names byte for byte, as this does, was not checked.
