@TestOn('windows')
library;

import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:x509_cert_store/src/windows/crypt32.dart';
import 'package:x509_cert_store/src/windows/user32.dart';
import 'package:x509_cert_store/src/windows/windows_cert_store.dart';
import 'package:x509_cert_store/x509_cert_store.dart';

void main() {
  test('wincrypt sequence symbols resolve', () {
    expect(WincryptBindings.new, returnsNormally);
  });

  test('Root confirmation watch symbols resolve', () {
    expect(RootConfirmationBindings.new, returnsNormally);
  });

  test('GetLastError is callable and returns a DWORD', () {
    // Side-effect-free, and proves the resolved pointer is actually invocable
    // rather than merely non-null.
    expect(WincryptBindings().getLastError(), isA<int>());
  });

  _lastErrorSurvivesTheCallBoundary();
}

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
