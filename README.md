# X509 Certificate Store

A Dart package for Windows and macOS desktop applications that enables adding X.509 certificates to the local certificate store, and looking up whether one is already there. It reaches the platform certificate stores through `dart:ffi`, so it ships no compiled native code and works from Flutter apps and plain Dart programs alike.

[![pub package](https://img.shields.io/pub/v/x509_cert_store.svg)](https://pub.dev/packages/x509_cert_store)

## Features

- Add certificates to the Windows certificate store and macOS Keychain
- Look up whether a certificate is already in a store, without adding it and without any system dialog
- **Certificate trust settings support** - Optionally configure certificates as trusted (macOS only) using `setTrusted` parameter
- Support for the ROOT and MY stores on Windows; on macOS the store name selects how the certificate is trusted
- Various certificate addition types:
  - Add new certificates only
  - Add newer versions of certificates
  - Replace existing certificates
- Comprehensive error handling with descriptive error codes
- Automatic PEM/DER format detection and conversion
- Enhanced certificate management with improved duplicate detection
- No native build step: pure Dart plus `dart:ffi`, with no Flutter dependency

## Platform Support

| macOS | Windows | Linux |
|:-----:|:-------:|:-----:|
|   ✅   |    ✅    |   🔜   |

Linux support coming soon!

## Installation

```yaml
dependencies:
  x509_cert_store: ^3.1.0
```

Or run:

```
dart pub add x509_cert_store    # or: flutter pub add x509_cert_store
```

> **Upgrading from 2.x?** v3.0.0 replaces the native plugin with `dart:ffi`. The public API is unchanged, but the package is no longer a Flutter plugin - run `flutter clean` once after upgrading. See [MIGRATION.md](MIGRATION.md).
>
> **Upgrading from 1.x?** v2.0.0 introduced a breaking redesign of the result API, also covered in [MIGRATION.md](MIGRATION.md).

## Platform-specific Setup

### macOS Setup

To use this package on macOS, you need to configure the entitlements properly:

1. **Disable App Sandbox** in your `macos/Runner/*.entitlements` files (DebugProfile.entitlements, Release.entitlements):

```xml
<key>com.apple.security.app-sandbox</key>
<false/>
```

2. Add the Keychain access entitlement:

```xml
<key>com.apple.security.keychain</key>
<true/>
```

**Note:** The App Sandbox must be set to `false` to allow proper certificate operations and trust settings configuration.

### Windows Setup

No additional setup is required for Windows.

## Usage

```dart
import 'package:x509_cert_store/x509_cert_store.dart';

final x509CertStore = X509CertStore();

const String certificateBase64 = "MIIDKjCCAhKgAwIBAgIQFSHum2++9bhOXjAo4Z7...";

final result = await x509CertStore.addCertificate(
  storeName: X509StoreName.root,
  certificateBase64: certificateBase64,
  addType: X509AddType.addNew,
  setTrusted: true, // macOS only; ignored on Windows
);

switch (result) {
  case X509Success():
    print("Certificate added successfully");
  case X509Failure(code: X509ErrorCode.alreadyExist):
    print("Certificate already exists in the store");
  case X509Failure(code: X509ErrorCode.canceled):
    print("User canceled the certificate installation");
  case X509Failure(code: X509ErrorCode.accessDenied):
    print("Admin privileges required");
  case X509Failure(code: X509ErrorCode.invalidFormat):
    print("Invalid certificate format");
  case X509Failure(code: X509ErrorCode.unknown, nativeCode: var n):
    print("Unmapped failure (native code: $n)");
}
```

`X509Result` is a sealed type — the Dart compiler verifies that your `switch` covers every case, so adding a new `X509ErrorCode` value in the future will surface as a compile error rather than a silent fallthrough.

### Looking a certificate up

`containsCertificate` asks whether a store already holds a certificate, without adding it. It takes the same `storeName` and `certificateBase64` as `addCertificate`, adds nothing, and raises no system dialog, so it can decide whether to show your own explanation before `addCertificate` raises the Windows Root confirmation.

```dart
final lookup = await x509CertStore.containsCertificate(
  storeName: X509StoreName.root,
  certificateBase64: certificateBase64,
);

switch (lookup) {
  case X509Present():
    print("Already installed");
  case X509Absent():
    print("Not installed");
  case X509Failure(:final code, :final msg):
    print("Could not look ($code): $msg");
}
```

A certificate is present only when the store holds one with a byte-identical DER encoding: a renewed or regenerated certificate with the same subject, issuer or serial number is absent. Bytes after the certificate are ignored, as `addCertificate` ignores them, so the same value passed to both calls is present once added. Absent does not promise that `addCertificate` with `X509AddType.addNew` will add it: that call matches by issuer and serial number, so a certificate with the same issuer and serial number but another key is absent here and `alreadyExist` there. Invalid input fails as `invalidFormat` exactly as it does for `addCertificate`, before any store is touched.

## API Reference

### X509CertStore

The main class for interacting with the certificate store.

#### Methods

- `Future<X509Result> addCertificate({required X509StoreName storeName, required String certificateBase64, required X509AddType addType, bool setTrusted = false})`  
  Adds a certificate to the specified certificate store with optional trust settings. Returns a sealed `X509Result` — either `X509Success` or `X509Failure(code: X509ErrorCode, msg: String, nativeCode: int?)`.
  
  **Parameters:**
  - `storeName` - The target certificate store (ROOT or MY)
  - `certificateBase64` - The certificate in base64 format
  - `addType` - How to handle the certificate addition
  - `setTrusted` - Whether to configure the certificate as trusted (**macOS only**, ignored on Windows)

- `Future<X509Lookup> containsCertificate({required X509StoreName storeName, required String certificateBase64})`  
  Looks up whether the store holds a certificate with a byte-identical DER encoding, without adding it and without raising a system dialog. Returns a sealed `X509Lookup` — `X509Present`, `X509Absent`, or the same `X509Failure` that `addCertificate` returns.

### X509StoreName (enum)

Specifies the certificate store location.

- `root` - The trusted root certification authorities store
- `my` - The personal certificate store

### X509AddType (enum)

Specifies how to handle the certificate addition.

- `addNew` - Add only if the certificate doesn't exist
- `addNewer` - Add only if the certificate is newer than an existing one
- `addReplaceExisting` - Replace any existing certificate

### X509Result (sealed class)

Returned by `addCertificate`. Either `X509Success` (no fields) or `X509Failure` with:

- `code: X509ErrorCode` — cross-platform error category
- `msg: String` — human-readable failure description
- `nativeCode: int?` — raw native error code; set only for `X509ErrorCode.unknown`, when a platform call returned a code no category maps. It is null for every other category, and for an `unknown` that did not come from a native code (an unsupported platform, a failed allocation, an unexpected exception)

### X509Lookup (sealed class)

Returned by `containsCertificate`. One of:

- `X509Present` — the store holds a certificate whose DER encoding is identical to the one looked up
- `X509Absent` — the store was searched and holds no such certificate
- `X509Failure` — the store could not be searched, or the input was invalid; the same class, fields and categories as for `addCertificate`

### X509ErrorCode (enum)

Cross-platform error categories. Each maps from one or more platform-specific native error codes (Win32 `DWORD` on Windows, Security framework `OSStatus` on macOS). The mapping runs in Dart, immediately after the FFI call that produced the value.

- `canceled` — The user canceled the operation
- `alreadyExist` — The certificate already exists in the store
- `accessDenied` — Operation denied for permission reasons (e.g. admin privileges required for the ROOT store)
- `invalidFormat` — Certificate data could not be parsed (PEM/DER format issue or decode failure)
- `unknown` — A failure that maps to no other category; when it came from a native error code, `X509Failure.nativeCode` holds the raw value

## Platform-specific Behavior

### macOS

On macOS, certificates are managed through Keychain Services:

- The certificate itself is added to the user's **default keychain** for both store names. `X509StoreName` selects the *trust* mechanism, not the destination keychain
- **Trust Settings**: When `setTrusted: true` is explicitly specified, the certificate is configured as trusted via `security add-trusted-cert` (default is `false`)
- `X509StoreName.root` requests trust in the **admin domain**, elevating through `osascript`, so the user is prompted for an administrator password
- `X509StoreName.my` also requests trust in the **admin domain** (`add-trusted-cert -d`), but without elevating; per `security(1)`, changing admin trust settings requires running as root or administrator authentication
- **Fallback Mechanism**: If elevation fails or is declined, the unelevated `security` invocation is attempted instead
- Trust configuration is best effort: the certificate has already been added by that point, so a trust failure does not fail the operation
- Duplicate detection compares certificate identity as (issuer, serial number), parsed from the certificate's DER
- `containsCertificate` searches every keychain in the user's search list, with no keychain named, for both store names, so a certificate `addCertificate` added is found. A certificate only in the System keychain (`/Library/Keychains/System.keychain`), not in the user's keychain, is reported present under both store names (measured on the macOS CI runner)
- `containsCertificate` reports presence only: a certificate can be in a keychain without trust settings, and the lookup does not judge trust

### Windows

On Windows, certificates are added to the Windows Certificate Store according to the `X509StoreName` value specified:

- `X509StoreName.root` adds to the **Trusted Root Certification Authorities store** (automatically trusted)
- `X509StoreName.my` adds to the **Personal Certificate store**
- **Trust Settings**: The `setTrusted` parameter is ignored on Windows as certificates added to the ROOT store are automatically trusted by the system
- Depending on the certificate and store location, users may see a security prompt asking for confirmation
- Administrator privileges may be required for adding certificates to certain stores
- `containsCertificate` opens the same current-user store `addCertificate` opens. That view of `X509StoreName.root` includes the local machine's Trusted Root store: a certificate an administrator placed there, and not in the user's own store, is reported present (measured on Windows 11 10.0.26300)

## Example

Check the `/example` folder for a complete implementation demonstrating:
- Adding certificates with different addition types
- Proper error handling
- Loading a certificate file and encoding it as base64
- Platform-specific configurations

## Notes for Developers

If you're contributing to this package or integrating it into your application, note that:

1. For macOS, Keychain access is required, which is enabled through entitlements
2. For Windows, the package calls the Windows CryptoAPI (`crypt32.dll`) directly over `dart:ffi`, and `user32.dll` to keep the Root confirmation of a `ROOT` addition above the app window
3. There is no native build step. `dart test` runs the whole suite on any host; the platform FFI symbol lookups are pinned by `test/windows_ffi_symbols_test.dart` and `test/macos_ffi_symbols_test.dart`, which CI runs on their respective runners
4. `test/real_store_lookup_test.dart` writes to your certificate store and runs only with `X509_CERT_STORE_REAL_STORE_TESTS=1`, which the Windows and macOS CI jobs set

## License

MIT

## Contributing

Contributions are welcome! If you encounter any issues or have feature requests, please file them in the [issue tracker](https://github.com/kihyun1998/x509_cert_store/issues).