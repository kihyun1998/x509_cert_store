import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Direct FFI bindings to the handful of wincrypt entry points the plugin
/// needs. All of them take and return opaque handles, so no Win32 struct
/// layout has to be reproduced in Dart.
class WincryptBindings {
  WincryptBindings()
      : this._(
          DynamicLibrary.open('crypt32.dll'),
          DynamicLibrary.open('kernel32.dll'),
        );

  WincryptBindings._(DynamicLibrary crypt32, DynamicLibrary kernel32)
      : certOpenSystemStoreA = crypt32.lookupFunction<
            Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>),
            Pointer<Void> Function(
                Pointer<Void>, Pointer<Utf8>)>('CertOpenSystemStoreA'),
        certCreateCertificateContext = crypt32.lookupFunction<
            Pointer<Void> Function(Uint32, Pointer<Uint8>, Uint32),
            Pointer<Void> Function(
                int, Pointer<Uint8>, int)>('CertCreateCertificateContext'),
        certAddCertificateContextToStore = crypt32.lookupFunction<
            Int32 Function(
                Pointer<Void>, Pointer<Void>, Uint32, Pointer<Pointer<Void>>),
            int Function(Pointer<Void>, Pointer<Void>, int,
                Pointer<Pointer<Void>>)>('CertAddCertificateContextToStore'),
        certFindCertificateInStore = crypt32.lookupFunction<
            Pointer<Void> Function(Pointer<Void>, Uint32, Uint32, Uint32,
                Pointer<Void>, Pointer<Void>),
            Pointer<Void> Function(Pointer<Void>, int, int, int, Pointer<Void>,
                Pointer<Void>)>('CertFindCertificateInStore'),
        certFreeCertificateContext = crypt32.lookupFunction<
            Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)>('CertFreeCertificateContext'),
        certCloseStore = crypt32.lookupFunction<
            Int32 Function(Pointer<Void>, Uint32),
            int Function(Pointer<Void>, int)>('CertCloseStore'),
        getLastError = kernel32
            .lookupFunction<Uint32 Function(), int Function()>('GetLastError');

  /// `HCERTSTORE CertOpenSystemStoreA(HCRYPTPROV_LEGACY, LPCSTR)`
  final Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>)
      certOpenSystemStoreA;

  /// `PCCERT_CONTEXT CertCreateCertificateContext(DWORD, const BYTE*, DWORD)`
  final Pointer<Void> Function(int, Pointer<Uint8>, int)
      certCreateCertificateContext;

  /// `BOOL CertAddCertificateContextToStore(HCERTSTORE, PCCERT_CONTEXT, DWORD,
  /// PCCERT_CONTEXT*)`
  final int Function(Pointer<Void>, Pointer<Void>, int, Pointer<Pointer<Void>>)
      certAddCertificateContextToStore;

  /// `PCCERT_CONTEXT CertFindCertificateInStore(HCERTSTORE, DWORD, DWORD,
  /// DWORD, const void*, PCCERT_CONTEXT)`
  final Pointer<Void> Function(
          Pointer<Void>, int, int, int, Pointer<Void>, Pointer<Void>)
      certFindCertificateInStore;

  /// `BOOL CertFreeCertificateContext(PCCERT_CONTEXT)`
  final int Function(Pointer<Void>) certFreeCertificateContext;

  /// `BOOL CertCloseStore(HCERTSTORE, DWORD)`
  final int Function(Pointer<Void>, int) certCloseStore;

  /// `DWORD GetLastError(void)`
  ///
  /// The last-error value is thread-local, so it must be read on the same
  /// thread as the failing call and before anything else can overwrite it -
  /// including the loader, which is what [ensureBindingsResolved] exists to
  /// prevent.
  final int Function() getLastError;
}

final WincryptBindings _wincrypt = WincryptBindings();

/// Returns this isolate's [WincryptBindings]. Call this once at the start of
/// a store operation and make every wincrypt call through what it returns.
///
/// wincrypt reports failures through the thread-local Win32 last-error value,
/// and resolving a symbol runs `LoadLibrary` and `GetProcAddress`, which
/// succeed and reset it to 0.
WincryptBindings ensureBindingsResolved() {
  final bindings = _wincrypt;
  bindings.getLastError();
  return bindings;
}

/// `X509_ASN_ENCODING | PKCS_7_ASN_ENCODING`, the encoding pair the previous
/// C++ implementation passed to `CertCreateCertificateContext`.
const int x509AsnEncoding = 0x00000001;
const int pkcs7AsnEncoding = 0x00010000;
const int certEncodingTypes = x509AsnEncoding | pkcs7AsnEncoding;

/// `CERT_FIND_EXISTING`: `CERT_COMPARE_EXISTING` (13) shifted by
/// `CERT_COMPARE_SHIFT` (16). Microsoft documents it as "an exact match of
/// the specified certificate context".
const int certFindExisting = 13 << 16;

/// `CRYPT_E_NOT_FOUND`, which ends a `CertFindCertificateInStore` search.
const int cryptENotFound = 0x80092004;

/// Win32 error values that map onto an [X509ErrorCode] category.
const int cryptEExists = 0x80092005; // 2148081669
const int errorCancelled = 1223;
const int errorAccessDenied = 5;

/// The `CRYPT_E_ASN1_*` values whose `winerror.h` message describes malformed
/// input: `EOD`, `CORRUPT`, `LARGE`, `CONSTRAINT`, `BADREAL`, `BADTAG`,
/// `CHOICE`, `RULE`, `UTF8`, `NOEOD`.
const Set<int> cryptEAsn1MalformedInput = {
  0x80093102,
  0x80093103,
  0x80093104,
  0x80093105,
  0x8009310A,
  0x8009310B,
  0x8009310C,
  0x8009310D,
  0x8009310E,
  0x80093202,
};
