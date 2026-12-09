@TestOn('windows || mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:x509_cert_store/x509_cert_store.dart';

import 'fixtures/test_certificates.dart';

const String realStoreOptIn = 'X509_CERT_STORE_REAL_STORE_TESTS';

void main() {
  final enabled = Platform.environment[realStoreOptIn] == '1';

  group('containsCertificate against the real MY store', () {
    final store = X509CertStore();
    var addedHere = false;

    Future<X509Lookup> lookUp(String certificateBase64) =>
        store.containsCertificate(
          storeName: X509StoreName.my,
          certificateBase64: certificateBase64,
        );

    setUpAll(() async {
      final result = await store.addCertificate(
        storeName: X509StoreName.my,
        certificateBase64: certificateOneBase64,
        addType: X509AddType.addNew,
      );
      switch (result) {
        case X509Success():
          addedHere = true;
        case X509Failure(code: X509ErrorCode.alreadyExist):
          addedHere = false;
        case X509Failure():
          fail('Adding the fixture to MY failed, so nothing was looked up: '
              '$result');
      }
    });

    tearDownAll(() async {
      if (!addedHere) return;
      final removal = await _removeFromMy(certificateOneThumbprint);
      expect(removal.exitCode, 0, reason: '${removal.stdout}${removal.stderr}');
      expect(await lookUp(certificateOneBase64), const X509Absent());
    });

    test('the certificate just added is present', () async {
      expect(await lookUp(certificateOneBase64), const X509Present());
    });

    test('a certificate followed by extra bytes is present after it was added',
        () async {
      final certificate = base64.decode(certificateOneBase64);
      final trailing = base64.encode([...certificate, 0x00, 0x00, 0x00]);

      expect(await lookUp(trailing), const X509Present());
    });

    test('a certificate with the same subject that was never added is absent',
        () async {
      expect(await lookUp(certificateTwoBase64), const X509Absent());
    });

    test(
        'a certificate with the same issuer and serial but another key is '
        'absent', () async {
      expect(await lookUp(certificateOneTwinBase64), const X509Absent());
    });
  },
      skip: enabled
          ? false
          : 'writes to the current user\'s MY store; set $realStoreOptIn=1');
}

Future<ProcessResult> _removeFromMy(String thumbprint) {
  if (Platform.isWindows) {
    return Process.run('certutil', ['-user', '-delstore', 'My', thumbprint]);
  }
  return Process.run(
      '/usr/bin/security', ['delete-certificate', '-Z', thumbprint]);
}
