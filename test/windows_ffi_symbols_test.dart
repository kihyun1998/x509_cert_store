@TestOn('windows')
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:x509_cert_store/src/windows/crypt32.dart';
import 'package:x509_cert_store/src/windows/root_confirmation.dart';
import 'package:x509_cert_store/src/windows/windows_cert_store.dart';
import 'package:x509_cert_store/x509_cert_store.dart';

/// Resolves every Win32 symbol the Windows backend calls.
///
/// Under the previous C++ plugin a misspelled or missing API was a link
/// error. With FFI it is a runtime `ArgumentError` on the user's machine, so
/// the loads are pinned here instead. Reading [windowsBindings] and
/// [rootConfirmationBindings] is enough:
/// each entry is a lazily-initialized top-level `final` that opens the library
/// and performs the lookup on first access.
void main() {
  test('wincrypt sequence symbols resolve', () {
    for (final binding in windowsBindings) {
      expect(binding, isNotNull);
    }
  });

  test('Root confirmation watch symbols resolve', () {
    for (final binding in rootConfirmationBindings) {
      expect(binding, isNotNull);
    }
  });

  test('no watch binding is in windowsBindings', () {
    expect(windowsBindings.where(rootConfirmationBindings.contains), isEmpty);
  });

  test('GetLastError is callable and returns a DWORD', () {
    // Side-effect-free, and proves the resolved pointer is actually invocable
    // rather than merely non-null.
    expect(getLastError(), isA<int>());
  });

  _lastErrorSurvivesTheCallBoundary();
}

/// Regression test for the Win32 last-error clobber.
///
/// The bindings are lazily-initialized top-level finals, one copy per isolate.
/// The first read of `getLastError` therefore ran LoadLibrary and
/// GetProcAddress, which succeed and reset the last error to 0 - and that
/// first read was the one immediately after a failed wincrypt call. Every
/// failure collapsed into `X509ErrorCode.unknown` with `nativeCode: 0`, making
/// `alreadyExist` (CRYPT_E_EXISTS), `canceled` (ERROR_CANCELLED), and
/// `accessDenied` (ERROR_ACCESS_DENIED) unreachable. `ensureBindingsResolved`
/// closes that window.
void _lastErrorSurvivesTheCallBoundary() {
  test('a failed wincrypt call reports a non-zero Win32 error', () async {
    // 0xFF 0xFE 0xFD is neither DER nor PEM, so the store opens and
    // CertCreateCertificateContext rejects it. Nothing is written.
    final result = await WindowsCertStore().addCertificate(
      storeName: X509StoreName.my,
      der: Uint8List.fromList([0xFF, 0xFE, 0xFD]),
      addType: X509AddType.addNew,
      setTrusted: false,
    );

    expect(result, isA<X509Failure>());
    final failure = result as X509Failure;
    // The specific crypt error varies across Windows versions, and a mapped
    // one carries no nativeCode, so the value is read from the message; zero
    // is the bug, and it is what an unresolved binding produces.
    final winError =
        RegExp(r'Win32 error (\d+)').firstMatch(failure.msg)?.group(1);
    expect(winError, isNotNull, reason: failure.msg);
    expect(int.parse(winError!), isNot(0),
        reason: 'GetLastError was clobbered before Dart could read it');
  });
}
