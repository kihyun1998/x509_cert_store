import 'x509_store_enums.dart' show X509ErrorCode;

/// Result of an X.509 certificate operation.
///
/// A sealed hierarchy: every result is either [X509Success] or [X509Failure].
/// Consumers should pattern-match on the result to handle the success and
/// failure paths exhaustively.
///
/// Example:
/// ```dart
/// final result = await certStore.addCertificate(...);
/// switch (result) {
///   case X509Success():
///     print('OK');
///   case X509Failure(code: X509ErrorCode.alreadyExist):
///     print('Certificate already exists');
///   case X509Failure(code: X509ErrorCode.canceled):
///     print('User canceled');
///   case X509Failure(code: X509ErrorCode.unknown, nativeCode: var n):
///     print('Unmapped failure (native code: $n)');
///   case X509Failure(:final msg):
///     print('Other failure: $msg');
/// }
/// ```
sealed class X509Result {
  const X509Result();
}

/// Indicates that the certificate operation completed successfully.
final class X509Success extends X509Result {
  const X509Success();

  @override
  String toString() => 'X509Success()';

  @override
  bool operator ==(Object other) => other is X509Success;

  @override
  int get hashCode => 0;
}

/// Indicates that the certificate operation failed.
///
/// It is both an [X509Result] and an [X509Lookup]: adding and looking up
/// report a failure the same way.
///
/// [code] is the cross-platform [X509ErrorCode] category. [msg] is a
/// human-readable description suitable for logging. [nativeCode] is the
/// raw platform-specific error value, typically populated when [code] is
/// [X509ErrorCode.unknown] so consumers can diagnose unmapped failures.
final class X509Failure extends X509Result implements X509Lookup {
  /// The cross-platform error category.
  final X509ErrorCode code;

  /// Human-readable failure description.
  final String msg;

  /// Raw platform-specific native error code. May be null when no native
  /// code is associated with the failure (e.g. argument validation failures
  /// that originate on the Dart side).
  final int? nativeCode;

  const X509Failure({
    required this.code,
    required this.msg,
    this.nativeCode,
  });

  @override
  String toString() =>
      'X509Failure(code: $code, msg: "$msg", nativeCode: $nativeCode)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is X509Failure &&
        other.code == code &&
        other.msg == msg &&
        other.nativeCode == nativeCode;
  }

  @override
  int get hashCode => Object.hash(code, msg, nativeCode);
}

/// Result of looking a certificate up in a store with
/// `X509CertStore.containsCertificate`.
///
/// A sealed hierarchy: every lookup is [X509Present], [X509Absent] or
/// [X509Failure], so "not in the store" is never confused with "could not
/// look".
///
/// Example:
/// ```dart
/// final lookup = await certStore.containsCertificate(...);
/// switch (lookup) {
///   case X509Present():
///     print('Already installed');
///   case X509Absent():
///     print('Not installed');
///   case X509Failure(:final msg):
///     print('Could not look: $msg');
/// }
/// ```
sealed class X509Lookup {
  const X509Lookup();
}

/// The store holds a certificate whose DER encoding is identical to the one
/// looked up.
final class X509Present extends X509Lookup {
  const X509Present();

  @override
  String toString() => 'X509Present()';

  @override
  bool operator ==(Object other) => other is X509Present;

  @override
  int get hashCode => 1;
}

/// The store was searched and holds no certificate with an identical DER
/// encoding. A certificate with the same subject, issuer or serial number
/// but different bytes is absent.
final class X509Absent extends X509Lookup {
  const X509Absent();

  @override
  String toString() => 'X509Absent()';

  @override
  bool operator ==(Object other) => other is X509Absent;

  @override
  int get hashCode => 2;
}
