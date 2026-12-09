import 'dart:ffi';

import 'package:ffi/ffi.dart';

class RootConfirmationBindings {
  RootConfirmationBindings()
      : this._(
          DynamicLibrary.open('user32.dll'),
          DynamicLibrary.open('kernel32.dll'),
        );

  RootConfirmationBindings._(DynamicLibrary user32, DynamicLibrary kernel32)
      : getCurrentProcessId =
            kernel32.lookupFunction<Uint32 Function(), int Function()>(
                'GetCurrentProcessId'),
        getConsoleWindow =
            kernel32.lookupFunction<IntPtr Function(), int Function()>(
                'GetConsoleWindow'),
        getForegroundWindow =
            user32.lookupFunction<IntPtr Function(), int Function()>(
                'GetForegroundWindow'),
        getWindowThreadProcessId = user32.lookupFunction<
            Uint32 Function(IntPtr, Pointer<Uint32>),
            int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId'),
        findWindowExW = user32.lookupFunction<
            IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
            int Function(
                int, int, Pointer<Utf16>, Pointer<Utf16>)>('FindWindowExW'),
        isWindowVisible =
            user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
                'IsWindowVisible'),
        getWindow = user32.lookupFunction<IntPtr Function(IntPtr, Uint32),
            int Function(int, int)>('GetWindow'),
        // winuser.h defines `SetWindowLongPtrW` as `SetWindowLongW` outside
        // `_WIN64`, so 32-bit user32.dll is looked up by that name.
        setWindowLongPtrW = user32.lookupFunction<
                IntPtr Function(IntPtr, Int32, IntPtr),
                int Function(int, int, int)>(
            Abi.current() == Abi.windowsIA32
                ? 'SetWindowLongW'
                : 'SetWindowLongPtrW'),
        setWindowPos = user32.lookupFunction<
            Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
            int Function(int, int, int, int, int, int, int)>('SetWindowPos');

  final int Function() getCurrentProcessId;
  final int Function() getConsoleWindow;
  final int Function() getForegroundWindow;
  final int Function(int, Pointer<Uint32>) getWindowThreadProcessId;
  final int Function(int, int, Pointer<Utf16>, Pointer<Utf16>) findWindowExW;
  final int Function(int) isWindowVisible;
  final int Function(int, int) getWindow;
  final int Function(int, int, int) setWindowLongPtrW;
  final int Function(int, int, int, int, int, int, int) setWindowPos;
}

final Pointer<Utf16> wcDialog = Pointer.fromAddress(0x8002);

const int gwlpHwndParent = -8;
const int gwOwner = 4;
const int hwndTop = 0;
const int swpNoSize = 0x0001;
const int swpNoMove = 0x0002;
