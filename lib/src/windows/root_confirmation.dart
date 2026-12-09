import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../x509_res_result.dart';
import 'user32.dart';

typedef ConfirmationLook = bool Function();

final RootConfirmationBindings _bindings = RootConfirmationBindings();

Future<X509Result> addWhileWatching(
  Future<X509Result> Function() add,
  ConfirmationLook? Function() startWatch, {
  Duration interval = const Duration(milliseconds: 100),
}) async {
  ConfirmationLook? look;
  try {
    look = startWatch();
  } catch (_) {
    look = null;
  }
  final watch = look;
  final timer = watch == null
      ? null
      : Timer.periodic(interval, (timer) {
          try {
            if (watch()) timer.cancel();
          } catch (_) {
            timer.cancel();
          }
        });
  try {
    return await add();
  } finally {
    timer?.cancel();
  }
}

ConfirmationLook? startRootConfirmationWatch({int? console}) {
  final bindings = _bindings;
  final process = bindings.getCurrentProcessId();
  final owner =
      _ownerWindow(bindings, process, console ?? bindings.getConsoleWindow());
  if (owner == 0) return null;
  final present = _dialogsOf(bindings, process).toSet();
  return () {
    for (final dialog in _dialogsOf(bindings, process)) {
      if (present.contains(dialog) ||
          bindings.isWindowVisible(dialog) == 0 ||
          bindings.getWindow(dialog, gwOwner) != 0) {
        continue;
      }
      // GWLP_HWNDPARENT sets the owner of a top-level window; doing so on a
      // window crypt32 created is not a documented use. See #52.
      bindings.setWindowLongPtrW(dialog, gwlpHwndParent, owner);
      bindings.setWindowPos(dialog, hwndTop, 0, 0, 0, 0, swpNoSize | swpNoMove);
      return true;
    }
    return false;
  };
}

int _ownerWindow(RootConfirmationBindings bindings, int process, int console) {
  final foreground = bindings.getForegroundWindow();
  if (foreground != 0 &&
      foreground != console &&
      _processOf(bindings, foreground) == process) {
    return foreground;
  }
  for (final window in _topLevelWindows(bindings, nullptr)) {
    if (window != console &&
        _processOf(bindings, window) == process &&
        bindings.isWindowVisible(window) != 0 &&
        bindings.getWindow(window, gwOwner) == 0) {
      return window;
    }
  }
  return 0;
}

Iterable<int> _dialogsOf(RootConfirmationBindings bindings, int process) =>
    _topLevelWindows(bindings, wcDialog)
        .where((window) => _processOf(bindings, window) == process);

Iterable<int> _topLevelWindows(
    RootConfirmationBindings bindings, Pointer<Utf16> windowClass) {
  final windows = <int>{};
  var window = 0;
  while (true) {
    window = bindings.findWindowExW(0, window, windowClass, nullptr);
    if (window == 0 || !windows.add(window)) return windows;
  }
}

int _processOf(RootConfirmationBindings bindings, int window) {
  final process = calloc<Uint32>();
  try {
    bindings.getWindowThreadProcessId(window, process);
    return process.value;
  } finally {
    calloc.free(process);
  }
}
