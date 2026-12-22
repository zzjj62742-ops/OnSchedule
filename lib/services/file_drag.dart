import 'dart:ffi';
import 'package:ffi/ffi.dart';

void dragFile(String path) {
  final runner = DynamicLibrary.executable();
  if (!runner.providesSymbol('DragAttachment')) return;
  final drag = runner.lookupFunction<Void Function(Pointer<Utf16>),
      void Function(Pointer<Utf16>)>('DragAttachment');
  using((arena) => drag(path.toNativeUtf16(allocator: arena)));
}
