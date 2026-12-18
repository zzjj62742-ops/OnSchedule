import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WebDavConfig {
  static const defaultFolder = 'OnSchedule';

  static String folderOrDefault(String? value) {
    final folder = value?.trim() ?? '';
    return folder.isEmpty ? defaultFolder : folder;
  }

  final String serverUrl;
  final String remoteFolder;
  final String username;
  final String password;
  final bool autoSync;
  final DateTime? lastSyncAt;

  const WebDavConfig({
    this.serverUrl = 'https://dav.jianguoyun.com/dav/',
    this.remoteFolder = defaultFolder,
    this.username = '',
    this.password = '',
    this.autoSync = true,
    this.lastSyncAt,
  });

  bool get isConfigured =>
      serverUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.trim().isNotEmpty;

  WebDavConfig copyWith({
    String? serverUrl,
    String? remoteFolder,
    String? username,
    String? password,
    bool? autoSync,
    DateTime? lastSyncAt,
  }) {
    return WebDavConfig(
      serverUrl: serverUrl ?? this.serverUrl,
      remoteFolder: remoteFolder ?? this.remoteFolder,
      username: username ?? this.username,
      password: password ?? this.password,
      autoSync: autoSync ?? this.autoSync,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    );
  }
}

class SettingsService {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  static const _secureStorage = FlutterSecureStorage();
  static const _kServerUrl = 'webdav_server_url';
  static const _kRemoteFolder = 'webdav_remote_folder';
  static const _kUsername = 'webdav_username';
  static const _kPassword = 'webdav_password';
  static const _kAutoSync = 'webdav_auto_sync';
  static const _kLastSync = 'webdav_last_sync';

  Future<String?> _readSecurePassword() async {
    try {
      return await _secureStorage.read(key: _kPassword);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _writeSecurePassword(String password) async {
    try {
      await _secureStorage.write(key: _kPassword, value: password);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<WebDavConfig> loadWebDavConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final lastMs = prefs.getInt(_kLastSync);
    var password = await _readSecurePassword();
    if (password == null || password.isEmpty) {
      final legacyPassword = prefs.getString(_kPassword) ?? '';
      if (legacyPassword.isNotEmpty) {
        password = legacyPassword;
        if (await _writeSecurePassword(legacyPassword)) {
          await prefs.remove(_kPassword);
        }
      }
    }
    return WebDavConfig(
      serverUrl:
          prefs.getString(_kServerUrl) ?? 'https://dav.jianguoyun.com/dav/',
      remoteFolder:
          WebDavConfig.folderOrDefault(prefs.getString(_kRemoteFolder)),
      username: prefs.getString(_kUsername) ?? '',
      password: password ?? '',
      autoSync: prefs.getBool(_kAutoSync) ?? true,
      lastSyncAt: lastMs != null
          ? DateTime.fromMillisecondsSinceEpoch(lastMs, isUtc: true)
          : null,
    );
  }

  Future<void> saveWebDavConfig(WebDavConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmedPassword = config.password.trim();
    await prefs.setString(_kServerUrl, config.serverUrl.trim());
    await prefs.setString(
      _kRemoteFolder,
      WebDavConfig.folderOrDefault(config.remoteFolder),
    );
    await prefs.setString(_kUsername, config.username.trim());
    if (await _writeSecurePassword(trimmedPassword)) {
      await prefs.remove(_kPassword);
    } else {
      await prefs.setString(_kPassword, trimmedPassword);
    }
    await prefs.setBool(_kAutoSync, config.autoSync);
    if (config.lastSyncAt != null) {
      await prefs.setInt(
        _kLastSync,
        config.lastSyncAt!.toUtc().millisecondsSinceEpoch,
      );
    }
  }

  Future<void> updateLastSyncAt(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kLastSync, time.toUtc().millisecondsSinceEpoch);
  }
}
