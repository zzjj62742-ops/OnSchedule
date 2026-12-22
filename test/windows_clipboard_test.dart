import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/services/windows_clipboard.dart';
import 'package:win32/win32.dart';

void main() {
  // Only replace clipboard contents on the disposable GitHub runner.
  test('Windows native image and file clipboard round trip', () async {
    final dir = await Directory.systemTemp.createTemp('ons-clip-');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/截图.png';
    expect(
        await WindowsClipboard.copy(File('assets/app_icon.png').absolute.path,
            image: true),
        isTrue);
    expect(IsClipboardFormatAvailable(CLIPBOARD_FORMAT.CF_HDROP), isNot(0));
    expect(await WindowsClipboard.pastePng(path), isTrue);
    expect((await File(path).readAsBytes()).take(8),
        [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(await WindowsClipboard.copy(path, image: false), isTrue);
    expect(IsClipboardFormatAvailable(CLIPBOARD_FORMAT.CF_HDROP), isNot(0));
    expect(await WindowsClipboard.pastePng('${dir.path}/empty.png'), isFalse);
  },
      skip: !Platform.isWindows ||
          Platform.environment['RUNNER_ENVIRONMENT'] != 'github-hosted');
}
