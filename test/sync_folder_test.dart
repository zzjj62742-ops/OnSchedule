import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:onschedule/services/settings_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('new and blank sync folders default to OnSchedule', () async {
    expect(const WebDavConfig().remoteFolder, 'OnSchedule');
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsService.instance;
    expect((await settings.loadWebDavConfig()).remoteFolder, 'OnSchedule');
    await settings.saveWebDavConfig(const WebDavConfig(remoteFolder: '  '));
    expect(
        (await SharedPreferences.getInstance())
            .getString('webdav_remote_folder'),
        'OnSchedule');
  });
  test('upgrade preserves configured sync locations', () async {
    for (final name in ['TickFlow', 'OnSchedule', 'work/tasks']) {
      SharedPreferences.setMockInitialValues({'webdav_remote_folder': name});
      expect((await SettingsService.instance.loadWebDavConfig()).remoteFolder,
          name);
    }
  });
}
