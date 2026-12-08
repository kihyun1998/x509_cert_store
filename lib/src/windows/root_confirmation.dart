import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../x509_res_result.dart';
import 'crypt32.dart' show getConsoleWindow, getCurrentProcessId;
import 'user32.dart';

typedef ConfirmationLook = bool Function();

final List<Function> rootConfirmationBindings = [
  getCurrentProcessId,
  getConsoleWindow,
  getForegroundWindow,
  getWindowThreadProcessId,
  findWindowExW,
  isWindowVisible,
  getWindow,
  setWindowLongPtrW,
  setWindowPos,
];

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
  rootConfirmationBindings.length;
  final process = getCurrentProcessId();
  final owner = _ownerWindow(process, console ?? getConsoleWindow());
  if (owner == 0) return null;
  final present = _dialogsOf(process).toSet();
  return () {
    for (final dialog in _dialogsOf(process)) {
      if (present.contains(dialog) ||
          isWindowVisible(dialog) == 0 ||
          getWindow(dialog, gwOwner) != 0) {
        continue;
      }
      // GWLP_HWNDPARENT sets the owner of a top-level window; doing so on a
      // window crypt32 created is not a documented use. See #52.
      setWindowLongPtrW(dialog, gwlpHwndParent, owner);
      setWindowPos(dialog, hwndTop, 0, 0, 0, 0, swpNoSize | swpNoMove);
      return true;
    }
    return false;
  };
}

int _ownerWindow(int process, int console) {
  final foreground = getForegroundWindow();
  if (foreground != 0 &&
      foreground != console &&
      _processOf(foreground) == process) {
    return foreground;
  }
  for (final window in _topLevelWindows(nullptr)) {
    if (window != console &&
        _processOf(window) == process &&
        isWindowVisible(window) != 0 &&
        getWindow(window, gwOwner) == 0) {
      return window;
    }
  }
  return 0;
}

Iterable<int> _dialogsOf(int process) =>
    _topLevelWindows(wcDialog).where((window) => _processOf(window) == process);

Iterable<int> _topLevelWindows(Pointer<Utf16> windowClass) {
  final windows = <int>{};
  var window = 0;
  while (true) {
    window = findWindowExW(0, window, windowClass, nullptr);
    if (window == 0 || !windows.add(window)) return windows;
  }
}

int _processOf(int window) {
  final process = calloc<Uint32>();
  try {
    getWindowThreadProcessId(window, process);
    return process.value;
  } finally {
    calloc.free(process);
  }
}
