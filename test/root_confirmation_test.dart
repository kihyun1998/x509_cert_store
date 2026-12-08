import 'dart:async';

import 'package:test/test.dart';
import 'package:x509_cert_store/src/windows/root_confirmation.dart';
import 'package:x509_cert_store/x509_cert_store.dart';

void main() {
  group('addWhileWatching', () {
    const interval = Duration(milliseconds: 1);
    late X509Result declined;

    setUp(() {
      declined = X509Failure(code: X509ErrorCode.canceled, msg: 'declined');
    });

    Future<void> until(bool Function() condition) async {
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (!condition()) {
        if (DateTime.now().isAfter(deadline)) fail('condition never held');
        await Future<void>.delayed(interval);
      }
    }

    test('returns what the addition returns when the watch fails to start',
        () async {
      var added = 0;
      final result = await addWhileWatching(
        () async {
          added++;
          return declined;
        },
        () => throw StateError('user32 unavailable'),
        interval: interval,
      );

      expect(result, same(declined));
      expect(added, 1);
    });

    test('returns what the addition returns when a look fails', () async {
      final addition = Completer<X509Result>();
      var looks = 0;
      final result = addWhileWatching(
        () => addition.future,
        () => () {
          looks++;
          throw StateError('SetWindowPos failed');
        },
        interval: interval,
      );

      await until(() => looks > 0);
      await Future<void>.delayed(interval * 20);
      addition.complete(declined);

      expect(await result, same(declined));
      expect(looks, 1, reason: 'a failed look ends the watch');
    });

    test('stops looking once the addition completes', () async {
      final addition = Completer<X509Result>();
      var looks = 0;
      final result = addWhileWatching(
        () => addition.future,
        () => () {
          looks++;
          return false;
        },
        interval: interval,
      );

      await until(() => looks > 2);
      addition.complete(declined);
      await result;
      final looksAtCompletion = looks;
      await Future<void>.delayed(interval * 20);

      expect(looks, looksAtCompletion);
    });

    test('stops looking once a look has re-owned the confirmation', () async {
      final addition = Completer<X509Result>();
      var looks = 0;
      final result = addWhileWatching(
        () => addition.future,
        () => () {
          looks++;
          return true;
        },
        interval: interval,
      );

      await until(() => looks > 0);
      await Future<void>.delayed(interval * 20);
      addition.complete(declined);

      expect(await result, same(declined));
      expect(looks, 1);
    });

    test('looks at nothing when there is no owner window', () async {
      var started = 0;
      final result = await addWhileWatching(
        () async {
          await Future<void>.delayed(interval * 20);
          return declined;
        },
        () {
          started++;
          return null;
        },
        interval: interval,
      );

      expect(result, same(declined));
      expect(started, 1);
    });

    test('starts the watch before the addition starts', () async {
      final order = <String>[];
      await addWhileWatching(
        () async {
          order.add('add');
          return declined;
        },
        () {
          order.add('watch');
          return null;
        },
        interval: interval,
      );

      expect(order, ['watch', 'add']);
    });

    test('passes an error from the addition through unchanged', () async {
      final error = StateError('worker isolate failed');
      await expectLater(
        addWhileWatching(
          () async => throw error,
          () => () => false,
          interval: interval,
        ),
        throwsA(same(error)),
      );
    });
  });

  test('a process with no window of its own starts no watch', () {
    expect(startRootConfirmationWatch(), isNull);
  }, testOn: 'windows');
}
