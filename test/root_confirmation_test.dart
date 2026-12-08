import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'package:test/test.dart';
import 'package:x509_cert_store/src/windows/root_confirmation.dart';
import 'package:x509_cert_store/src/windows/user32.dart';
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

  group('on Windows', () {
    test('a process with no window of its own starts no watch', () {
      expect(startRootConfirmationWatch(), isNull);
    });

    test('a user32 symbol that fails to resolve leaves the result unchanged',
        () async {
      final declined = X509Failure(code: X509ErrorCode.canceled, msg: 'no');
      var added = 0;
      final result = await addWhileWatching(
        () async {
          added++;
          return declined;
        },
        () {
          DynamicLibrary.open('user32.dll')
              .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
                  'SetWindowPosNotAFunction');
          return startRootConfirmationWatch();
        },
      );

      expect(result, same(declined));
      expect(added, 1);
    });

    test('the console window is never the owner', () {
      final windows = _Windows();
      try {
        final console = windows.owner();
        expect(startRootConfirmationWatch(console: console), isNull);
      } finally {
        windows.destroy();
      }
    });

    test('a look re-owns a new unowned confirmation and raises it', () {
      final windows = _Windows();
      try {
        final foreground = getForegroundWindow();
        final owner = windows.owner();
        final look = startRootConfirmationWatch();
        expect(look, isNotNull);

        expect(look!(), isFalse, reason: 'no confirmation yet');
        final confirmation = windows.dialog();
        expect(look(), isTrue);

        expect(getWindow(confirmation, gwOwner), owner);
        expect(getForegroundWindow(), foreground);
      } finally {
        windows.destroy();
      }
    });

    test('a look skips a new dialog that already has an owner', () {
      final windows = _Windows();
      try {
        final foreground = getForegroundWindow();
        final owner = windows.owner();
        final other = windows.owner(visible: false);
        final look = startRootConfirmationWatch();
        expect(look, isNotNull);

        final owned = windows.dialog(owner: other);
        expect(look!(), isFalse);
        expect(getWindow(owned, gwOwner), other);

        final confirmation = windows.dialog();
        expect(look(), isTrue);
        expect(getWindow(confirmation, gwOwner), owner);
        expect(getWindow(owned, gwOwner), other);
        expect(getForegroundWindow(), foreground);
      } finally {
        windows.destroy();
      }
    });
  }, testOn: 'windows');
}

final DynamicLibrary _user32 = DynamicLibrary.open('user32.dll');

final int Function(int, Pointer<Utf16>, Pointer<Utf16>, int, int, int, int, int,
        int, int, Pointer<Void>, Pointer<Void>) _createWindowExW =
    _user32.lookupFunction<
        IntPtr Function(Uint32, Pointer<Utf16>, Pointer<Utf16>, Uint32, Int32,
            Int32, Int32, Int32, IntPtr, IntPtr, Pointer<Void>, Pointer<Void>),
        int Function(int, Pointer<Utf16>, Pointer<Utf16>, int, int, int, int,
            int, int, int, Pointer<Void>, Pointer<Void>)>('CreateWindowExW');

final int Function(int) _destroyWindow = _user32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('DestroyWindow');

const int _wsPopup = 0x80000000;
const int _wsVisible = 0x10000000;
const int _wsExToolWindow = 0x00000080;
const int _wsExNoActivate = 0x08000000;

class _Windows {
  final List<int> _created = [];

  int owner({bool visible = true}) {
    final windowClass = 'Static'.toNativeUtf16();
    try {
      return _create(windowClass, 0, visible);
    } finally {
      calloc.free(windowClass);
    }
  }

  int dialog({int owner = 0}) => _create(wcDialog, owner, true);

  int _create(Pointer<Utf16> windowClass, int owner, bool visible) {
    final window = _createWindowExW(
      _wsExNoActivate | _wsExToolWindow,
      windowClass,
      nullptr,
      _wsPopup | (visible ? _wsVisible : 0),
      -32000,
      -32000,
      10,
      10,
      owner,
      0,
      nullptr,
      nullptr,
    );
    if (window == 0) fail('CreateWindowExW failed');
    _created.add(window);
    return window;
  }

  void destroy() {
    for (final window in _created.reversed) {
      _destroyWindow(window);
    }
  }
}
