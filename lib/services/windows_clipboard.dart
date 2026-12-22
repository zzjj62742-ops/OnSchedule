import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

// Keep the Windows clipboard lock synchronous and on one thread. PNG encoding
// happens after releasing it, away from Flutter's UI isolate.
class WindowsClipboard {
  static Future<bool> pastePng(String path) => _run(() => _paste(path));
  static Future<bool> copy(String path, {required bool image}) =>
      _run(() => _clipboard(() {
            if (EmptyClipboard() == 0) return false;
            final file = _copyFile(path);
            final bitmap = image && _copyBitmap(path);
            return file || bitmap;
          }, writing: true));

  static Future<bool> _run(bool Function() operation) async {
    if (!Platform.isWindows) return false;
    try {
      return await Isolate.run(operation);
    } catch (_) {
      return false;
    }
  }
}

bool _clipboard(bool Function() action, {bool writing = false}) =>
    using((arena) {
      // A null owner cannot transfer ownership via SetClipboardData.
      final hwnd = writing
          ? CreateWindowEx(0, 'STATIC'.toNativeUtf16(allocator: arena), nullptr,
              0, 0, 0, 0, 0, HWND_MESSAGE, 0, 0, nullptr)
          : 0;
      if (writing && hwnd == 0) return false;
      try {
        for (var i = 0; i < 6; i++) {
          if (OpenClipboard(hwnd) != 0) {
            try {
              return action();
            } finally {
              CloseClipboard();
            }
          }
          sleep(const Duration(milliseconds: 12));
        }
        return false;
      } finally {
        if (hwnd != 0) DestroyWindow(hwnd);
      }
    });

final _gdi = DynamicLibrary.open('gdiplus.dll');
final _startup = _gdi.lookupFunction<
    Int32 Function(Pointer<IntPtr>, Pointer<Void>, Pointer<Void>),
    int Function(
        Pointer<IntPtr>, Pointer<Void>, Pointer<Void>)>('GdiplusStartup');
final _shutdown =
    _gdi.lookupFunction<Void Function(IntPtr), void Function(int)>(
        'GdiplusShutdown');
final _dispose = _gdi.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
    'GdipDisposeImage');
final _fromBitmap = _gdi.lookupFunction<
    Int32 Function(IntPtr, IntPtr, Pointer<IntPtr>),
    int Function(int, int, Pointer<IntPtr>)>('GdipCreateBitmapFromHBITMAP');
final _save = _gdi.lookupFunction<
    Int32 Function(IntPtr, Pointer<Utf16>, Pointer<GUID>, Pointer<Void>),
    int Function(int, Pointer<Utf16>, Pointer<GUID>,
        Pointer<Void>)>('GdipSaveImageToFile');
final _load = _gdi.lookupFunction<
    Int32 Function(Pointer<Utf16>, Pointer<IntPtr>),
    int Function(Pointer<Utf16>, Pointer<IntPtr>)>('GdipCreateBitmapFromFile');
final _toBitmap = _gdi.lookupFunction<
    Int32 Function(IntPtr, Pointer<IntPtr>, Uint32),
    int Function(int, Pointer<IntPtr>, int)>('GdipCreateHBITMAPFromBitmap');

final class _StartupInput extends Struct {
  @Uint32()
  external int version;
  external Pointer<Void> debugCallback;
  @Int32()
  external int suppressThread;
  @Int32()
  external int suppressCodecs;
}

bool _withImage(bool Function(Arena, Pointer<IntPtr>) action) => using((arena) {
      final token = arena<IntPtr>();
      final input = arena<_StartupInput>();
      input.ref.version = 1;
      input.ref.suppressCodecs = 1;
      final image = arena<IntPtr>();
      if (_startup(token, input.cast(), nullptr) != 0) return false;
      try {
        return action(arena, image);
      } finally {
        if (image.value != 0) _dispose(image.value);
        _shutdown(token.value);
      }
    });

bool _paste(String path) {
  if (IsClipboardFormatAvailable(CLIPBOARD_FORMAT.CF_BITMAP) == 0) return false;
  return _withImage((arena, image) {
    if (!_clipboard(() {
      final bitmap = GetClipboardData(CLIPBOARD_FORMAT.CF_BITMAP);
      return bitmap != 0 && _fromBitmap(bitmap, 0, image) == 0;
    })) {
      return false;
    }
    final png = GUIDFromString('{557cf406-1a04-11d3-9a73-0000f81ef32e}',
        allocator: arena);
    final file = File(path);
    if (file.existsSync()) return false;
    if (_save(
            image.value, path.toNativeUtf16(allocator: arena), png, nullptr) ==
        0) {
      return true;
    }
    if (file.existsSync()) file.deleteSync();
    return false;
  });
}

bool _publish(int format, int handle) => SetClipboardData(format, handle) != 0;

bool _copyBitmap(String path) => _withImage((arena, image) {
      if (_load(path.toNativeUtf16(allocator: arena), image) != 0) return false;
      final bitmap = arena<IntPtr>();
      if (_toBitmap(image.value, bitmap, 0xffffffff) != 0) return false;
      if (_publish(CLIPBOARD_FORMAT.CF_BITMAP, bitmap.value)) return true;
      DeleteObject(bitmap.value);
      return false;
    });

bool _copyFile(String path) {
  final units = path.codeUnits;
  final offset = sizeOf<DROPFILES>();
  final handle = GlobalAlloc(
      GLOBAL_ALLOC_FLAGS.GMEM_MOVEABLE | GLOBAL_ALLOC_FLAGS.GMEM_ZEROINIT,
      offset + 2 * (units.length + 2));
  if (handle == nullptr) return false;
  var sent = false;
  try {
    final data = GlobalLock(handle);
    if (data == nullptr) return false;
    try {
      data.cast<DROPFILES>().ref
        ..pFiles = offset
        ..fWide = 1;
      (data.cast<Uint8>() + offset)
          .cast<Uint16>()
          .asTypedList(units.length)
          .setAll(0, units);
    } finally {
      GlobalUnlock(handle);
    }
    sent = _publish(CLIPBOARD_FORMAT.CF_HDROP, handle.address);
    return sent;
  } finally {
    if (!sent) GlobalFree(handle);
  }
}
