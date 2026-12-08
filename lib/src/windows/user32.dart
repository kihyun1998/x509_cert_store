import 'dart:ffi';

import 'package:ffi/ffi.dart';

final DynamicLibrary _user32 = DynamicLibrary.open('user32.dll');

/// `HWND GetForegroundWindow(void)`
final int Function() getForegroundWindow = _user32
    .lookupFunction<IntPtr Function(), int Function()>('GetForegroundWindow');

/// `DWORD GetWindowThreadProcessId(HWND, LPDWORD)`
final int Function(int, Pointer<Uint32>) getWindowThreadProcessId =
    _user32.lookupFunction<Uint32 Function(IntPtr, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');

/// `HWND FindWindowExW(HWND, HWND, LPCWSTR, LPCWSTR)`
final int Function(int, int, Pointer<Utf16>, Pointer<Utf16>) findWindowExW =
    _user32.lookupFunction<
        IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
        int Function(
            int, int, Pointer<Utf16>, Pointer<Utf16>)>('FindWindowExW');

/// `BOOL IsWindowVisible(HWND)`
final int Function(int) isWindowVisible =
    _user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
        'IsWindowVisible');

/// `HWND GetWindow(HWND, UINT)`
final int Function(int, int) getWindow = _user32.lookupFunction<
    IntPtr Function(IntPtr, Uint32), int Function(int, int)>('GetWindow');

/// `LONG_PTR SetWindowLongPtrW(HWND, int, LONG_PTR)`
///
/// winuser.h defines `SetWindowLongPtrW` as `SetWindowLongW` outside
/// `_WIN64`, so 32-bit user32.dll is looked up by that name.
final int Function(int, int, int) setWindowLongPtrW = _user32.lookupFunction<
        IntPtr Function(IntPtr, Int32, IntPtr), int Function(int, int, int)>(
    Abi.current() == Abi.windowsIA32 ? 'SetWindowLongW' : 'SetWindowLongPtrW');

/// `BOOL SetWindowPos(HWND, HWND, int, int, int, int, UINT)`
final int Function(int, int, int, int, int, int, int) setWindowPos =
    _user32.lookupFunction<
        Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
        int Function(int, int, int, int, int, int, int)>('SetWindowPos');

final Pointer<Utf16> wcDialog = Pointer.fromAddress(0x8002);

const int gwlpHwndParent = -8;
const int gwOwner = 4;
const int hwndTop = 0;
const int swpNoSize = 0x0001;
const int swpNoMove = 0x0002;
