import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class OcrService {
  OcrService._();

  static const _channel = MethodChannel('onschedule/widget');

  /// Extracts text from a local image file.
  /// - Android: delegates to native ML Kit Chinese text recognizer via MethodChannel.
  /// - Windows: invokes WinRT Windows.Media.Ocr.OcrEngine via PowerShell (offline, zero extra deps).
  /// - Other platforms or failures: returns empty string gracefully.
  static Future<String> extractTextFromImage(String imagePath) async {
    if (imagePath.trim().isEmpty) return '';
    try {
      if (Platform.isAndroid) {
        final text = await _channel.invokeMethod<String>(
          'extractTextFromImage',
          {'path': imagePath},
        );
        return (text ?? '').trim();
      }
      if (Platform.isWindows) {
        return await _extractWindowsOcr(imagePath);
      }
    } catch (_) {}
    return '';
  }

  static Future<String> _extractWindowsOcr(String imagePath) async {
    final escaped = imagePath.replaceAll("'", "''");
    final script = '''
Add-Type -AssemblyName System.Runtime.WindowsRuntime
\$null = [Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]
\$null = [Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]
\$null = [Windows.Graphics.Imaging.BitmapDecoder,Windows.Graphics,ContentType=WindowsRuntime]
function Await(\$t, \$r) {
  \$m = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { \$_.Name -eq 'AsTask' -and \$_.GetParameters().Count -eq 1 -and \$_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  \$task = \$m.MakeGenericMethod(\$r).Invoke(\$null, @(\$t))
  \$task.Wait() | Out-Null
  return \$task.Result
}
\$file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync('$escaped')) ([Windows.Storage.StorageFile])
\$stream = Await (\$file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
\$decoder = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync(\$stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
\$bitmap = Await (\$decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
\$engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
if (\$null -eq \$engine) { exit 0 }
\$result = Await (\$engine.RecognizeAsync(\$bitmap)) ([Windows.Media.Ocr.OcrResult])
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Write-Output \$result.Text
''';
    try {
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', script],
      ).timeout(const Duration(seconds: 15));
      if (res.exitCode == 0) {
        return (res.stdout as String).trim();
      }
    } catch (_) {}
    return '';
  }
}
