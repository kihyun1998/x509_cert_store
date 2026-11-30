# x509_cert_store

A plain Dart package that adds X.509 certificates to the Windows and macOS
certificate stores over `dart:ffi`.

## Agent docs

| When | Read |
|---|---|
| opening, reading, commenting on or labelling an issue | `docs/agents/issue-tracker.md` |
| a skill names a triage role | `docs/agents/triage-labels.md` — role → label string |
| before exploring an area | `GLOSSARY.md` and the `docs/adr/` records touching it — `docs/agents/domain.md` |

## Map

The territory map is [`docs/map/README.md`](docs/map/README.md).

- **Read before the change** — before designing one (`read-it`), open the
  territory that owns the code, walk its blast radius and its invariants.
- **Write after it lands** — once the change is complete (`sweep`), update
  the notes it made false.
- **Promotion, at the first fix.** When a fix reveals a fact, ask: does this
  hold at every site that shares the same assumption? If yes, the fix lands
  with an invariant note under `docs/map/invariant/`.

## Comments

A comment is one of: a license header; behaviour forced by an outside dependency, platform, vendor or protocol we cannot reshape (Rust's `SAFETY:` on `unsafe` is one); a tool directive; a doc comment on a public API; an issue or RFC link for a constraint the code cannot express. Nothing else: a surprise in our own code is fixed, not explained. A measured value, an outside constraint and the reason behind a design judgement go to the territory note under `docs/map/`. Where none seems to hold it, search the folder and the code symbol first; only then start a new note, named for what the system does there, not for the file. A workaround's reason goes nowhere: the workaround is fixed. History goes to the commit message. Comments written before this rule may still carry what the map keeps: never delete one whose content the map does not yet hold — move it there first.

The refactoring standard is `docs/agents/refactoring.md`; `check-it`'s refactoring reviewer reads it.

## Seams

- **Core:** the native-error → `X509ErrorCode` mapping. It lives in each
  platform backend (`lib/src/windows/`, `lib/src/macos/`), right after the FFI
  call that produced the `DWORD` / `OSStatus` — never above the backend seam
  (ADR-0001, amendment).
- **The seam:** `X509CertStoreBackend` (`lib/src/backend.dart`). Policy crosses
  it as arguments — store (`X509StoreName`), addition behaviour
  (`X509AddType`), `setTrusted` — and the core is agnostic to all three. Input
  normalization (base64, PEM → DER) happens above it.
- **The consumer owns:** the reaction to each `X509ErrorCode` — retry, an
  elevation prompt, a fallback store; the package decides none of them — and
  base64-encoding the certificate.
- **Contracts, not defects.** A report against either is a request to change
  the contract:
  - on macOS a trust failure after a successful add is swallowed; the
    certificate stays added.
  - `setTrusted` is ignored on Windows.
