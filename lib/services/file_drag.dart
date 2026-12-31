import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

String normalizeWindowsDragPath(String path) => path.replaceAll('/', '\\');

@visibleForTesting
void Function(String path)? dragFileOverride;

bool dragFile(String path) {
  final normalized = normalizeWindowsDragPath(path);
  final override = dragFileOverride;
  if (override != null) {
    override(normalized);
    return true;
  }
  if (!Platform.isWindows || normalized.isEmpty) return false;
  if (!File(normalized).existsSync()) return false;
  final runner = DynamicLibrary.executable();
  if (!runner.providesSymbol('DragAttachment')) return false;
  final drag = runner.lookupFunction<Void Function(Pointer<Utf16>),
      void Function(Pointer<Utf16>)>('DragAttachment');
  using((arena) => drag(normalized.toNativeUtf16(allocator: arena)));
  return true;
}
