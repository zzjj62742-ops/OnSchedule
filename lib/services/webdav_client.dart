import 'package:crypto/crypto.dart';
import 'settings_service.dart';
import 'package:onschedule/language.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class WebDavDownloadResult {
  final Uint8List? bytes;
  final String? etag;
  final bool notModified;

  const WebDavDownloadResult({
    this.bytes,
    this.etag,
    this.notModified = false,
  });
}

class WebDavException implements Exception {
  final int? statusCode;
  final int? retryAfterSeconds;
  final String message;

  WebDavException(this.message, {this.statusCode, this.retryAfterSeconds});

  @override
  String toString() => statusCode != null
      ? 'WebDAV ($statusCode): $message'
      : 'WebDAV: $message';
}

class _FileUpload extends http.BaseRequest {
  final File file;
  _FileUpload(Uri url, this.file) : super('PUT', url);
  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(file.openRead());
  }
}

class WebDavClient {
  final String baseUrl;
  final String username;
  final String password;
  final http.Client _client;

  WebDavClient({
    required String baseUrl,
    required this.username,
    required this.password,
    http.Client? client,
  })  : baseUrl = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/',
        _client = client ?? http.Client();

  Map<String, String> get _authHeaders {
    if (!WebDavConfig.safeEndpoint(baseUrl)) {
      throw WebDavException(tr('请使用 HTTPS 地址', 'Use an HTTPS server URL'));
    }
    final token = base64Encode(utf8.encode('$username:$password'));
    return {
      'Authorization': 'Basic $token',
      'User-Agent': 'OnSchedule',
    };
  }

  Uri _resolve(String relativePath) {
    final cleaned =
        relativePath.startsWith('/') ? relativePath.substring(1) : relativePath;
    return Uri.parse('$baseUrl$cleaned');
  }

  Future<void> testConnection() async {
    final request = http.Request('PROPFIND', Uri.parse(baseUrl));
    request.headers.addAll(_authHeaders);
    request.headers['Depth'] = '0';
    final streamed = await _client.send(request).timeout(
          const Duration(seconds: 15),
        );
    final status = streamed.statusCode;
    await streamed.stream.drain<void>();
    if (status == 401 || status == 403) {
      throw WebDavException(
          tr('账号或应用密码错误，请检查坚果云 WebDAV 应用密码',
              'Check your WebDAV account and app password'),
          statusCode: status);
    }
    if (status < 200 || status >= 300) {
      throw WebDavException(tr('连接 WebDAV 失败', 'WebDAV connection failed'),
          statusCode: status);
    }
  }

  Future<void> ensureDirectory(String relativePath) async {
    final normalized =
        relativePath.endsWith('/') ? relativePath : '$relativePath/';
    final request = http.Request('MKCOL', _resolve(normalized));
    request.headers.addAll(_authHeaders);
    final streamed = await _client.send(request).timeout(
          const Duration(seconds: 15),
        );
    final status = streamed.statusCode;
    await streamed.stream.drain<void>();
    // 201 Created, 405 Method Not Allowed (already exists), 301/409 (exists)
    if (status == 201 || status == 200 || status == 405 || status == 301) {
      return;
    }
    if (status == 401 || status == 403) {
      throw WebDavException(
          tr('没有目录创建权限，请检查账号密码', 'Cannot create folder. Check access.'),
          statusCode: status);
    }
    // Check with PROPFIND whether directory already exists
    if (!await exists(normalized)) {
      throw WebDavException(
          tr('无法创建远端目录 $normalized', 'Cannot create folder $normalized'),
          statusCode: status);
    }
  }

  Future<bool> exists(String relativePath) async {
    final request = http.Request('HEAD', _resolve(relativePath));
    request.headers.addAll(_authHeaders);
    final streamed = await _client.send(request).timeout(
          const Duration(seconds: 15),
        );
    final status = streamed.statusCode;
    await streamed.stream.drain<void>();
    if (status >= 200 && status < 300) return true;
    if (status == 404) return false;
    // Fallback to PROPFIND if HEAD is not allowed on collections
    if (status == 405 || status == 400) {
      final propReq = http.Request('PROPFIND', _resolve(relativePath));
      propReq.headers.addAll(_authHeaders);
      propReq.headers['Depth'] = '0';
      final propRes = await _client.send(propReq).timeout(
            const Duration(seconds: 15),
          );
      await propRes.stream.drain<void>();
      return propRes.statusCode >= 200 && propRes.statusCode < 300;
    }
    return false;
  }

  Future<Uint8List?> downloadBytes(String relativePath) async {
    final result = await downloadBytesConditional(relativePath);
    return result.bytes;
  }

  static int? _parseRetryAfter(Map<String, String> headers) {
    final raw = headers['retry-after']?.trim();
    if (raw == null || raw.isEmpty) return null;
    final seconds = int.tryParse(raw);
    if (seconds == null || seconds <= 0) return null;
    return seconds.clamp(1, 30);
  }

  Future<WebDavDownloadResult> downloadBytesConditional(
    String relativePath, {
    String? ifNoneMatch,
  }) async {
    final headers = {
      ..._authHeaders,
      'Accept-Encoding': 'identity',
      'Cache-Control': 'no-cache',
      if (ifNoneMatch != null && ifNoneMatch.isNotEmpty)
        'If-None-Match': ifNoneMatch,
    };
    final res = await _client
        .get(_resolve(relativePath), headers: headers)
        .timeout(const Duration(seconds: 60));
    if (res.statusCode == 304) {
      return WebDavDownloadResult(
        notModified: true,
        etag: res.headers['etag'] ?? ifNoneMatch,
      );
    }
    if (res.statusCode == 404) {
      return const WebDavDownloadResult(bytes: null);
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw WebDavException(
          tr('认证失败，请检查 WebDAV 账号密码', 'Check WebDAV credentials'),
          statusCode: res.statusCode);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw WebDavException(
        tr('下载失败: $relativePath', 'Download failed: $relativePath'),
        statusCode: res.statusCode,
        retryAfterSeconds: _parseRetryAfter(res.headers),
      );
    }
    return WebDavDownloadResult(
      bytes: res.bodyBytes,
      etag: res.headers['etag'],
    );
  }

  // Only an explicitly unsupported method may fall back to manual consent.
  Future<String?> lockExisting(String path) async {
    final req = http.Request('LOCK', _resolve(path))
      ..followRedirects = false
      ..headers.addAll({
        ..._authHeaders,
        'Depth': '0',
        'If-Match': '*',
        'Timeout': 'Second-180',
        'Content-Type': 'application/xml; charset=utf-8'
      })
      ..body =
          '<D:lockinfo xmlns:D="DAV:"><D:lockscope><D:exclusive/></D:lockscope><D:locktype><D:write/></D:locktype></D:lockinfo>';
    final res = await _client.send(req).timeout(const Duration(seconds: 15));
    await res.stream.drain<void>().timeout(const Duration(seconds: 15));
    final status = res.statusCode;
    if (status == 405 || status == 501) return null;
    if (status == 423) {
      throw WebDavException(
        tr('其他设备正在同步，请稍后再试', 'Another device is syncing. Try again shortly.'),
        statusCode: 423,
        retryAfterSeconds: _parseRetryAfter(res.headers),
      );
    }
    final token = res.headers['lock-token']?.trim();
    if (token == null ||
        !RegExp(r'^<[a-zA-Z][a-zA-Z0-9+.-]*:[^<>\s]+>$').hasMatch(token) ||
        (status != 200 && status != 201)) {
      throw WebDavException(
        tr('无法确认网盘写入锁，已暂停上传', 'Cannot verify write lock. Upload paused.'),
        statusCode: status,
        retryAfterSeconds: _parseRetryAfter(res.headers),
      );
    }
    if (status == 201) {
      await releaseLock(path, token);
      throw WebDavException(
          tr('云端文件已变化，请检查后重试', 'Remote file changed. Check before retrying.'));
    }
    return token;
  }

  Future<void> releaseLock(String path, String token) async {
    final req = http.Request('UNLOCK', _resolve(path))
      ..followRedirects = false
      ..headers.addAll({..._authHeaders, 'Lock-Token': token});
    final res = await _client.send(req).timeout(const Duration(seconds: 15));
    await res.stream.drain<void>().timeout(const Duration(seconds: 15));
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw WebDavException(
          tr('网盘未确认解锁，请稍后重试', 'Unlock not confirmed. Retry later.'),
          statusCode: res.statusCode);
    }
  }

  Future<String?> uploadBytes(
    String relativePath,
    Uint8List bytes, {
    String contentType = 'application/octet-stream',
    bool createOnly = false,
    String? ifMatch,
    String? lockToken,
  }) async {
    final headers = {
      ..._authHeaders,
      'Content-Type': contentType,
      if (lockToken != null) 'If': '($lockToken)',
      if (createOnly) 'If-None-Match': '*',
      if (ifMatch != null && ifMatch.isNotEmpty) 'If-Match': ifMatch,
    };
    final res = await _client
        .put(_resolve(relativePath), headers: headers, body: bytes)
        .timeout(const Duration(seconds: 90));
    if (res.statusCode == 412) {
      throw WebDavException(
        tr('远端数据已被其他设备更新，请重试合并', 'Remote changes detected. Sync again.'),
        statusCode: 412,
        retryAfterSeconds: _parseRetryAfter(res.headers),
      );
    }
    if (res.statusCode == 423) {
      throw WebDavException(
        tr('其他设备正在写入，请稍后重试', 'Remote file is locked. Retry shortly.'),
        statusCode: 423,
        retryAfterSeconds: _parseRetryAfter(res.headers),
      );
    }
    if (res.statusCode == 429 || res.statusCode == 503) {
      throw WebDavException(
        tr('网盘请求过于频繁或服务繁忙，请稍后重试',
            'WebDAV server is busy or rate-limiting. Retry later.'),
        statusCode: res.statusCode,
        retryAfterSeconds: _parseRetryAfter(res.headers),
      );
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw WebDavException(
          tr('上传认证失败，请检查 WebDAV 账号密码', 'Check credentials for upload'),
          statusCode: res.statusCode);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw WebDavException(
        tr('上传失败: $relativePath', 'Upload failed: $relativePath'),
        statusCode: res.statusCode,
        retryAfterSeconds: _parseRetryAfter(res.headers),
      );
    }
    return res.headers['etag'];
  }

  Future<void> uploadFile(String path, File file) async {
    final request = _FileUpload(_resolve(path), file)
      ..contentLength = await file.length()
      ..headers.addAll({
        ..._authHeaders,
        'Content-Type': 'application/octet-stream',
        'If-None-Match': '*'
      });
    final response =
        await _client.send(request).timeout(const Duration(minutes: 10));
    await response.stream.timeout(const Duration(seconds: 60)).drain<void>();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw WebDavException(tr('附件上传失败', 'Attachment upload failed'),
          statusCode: response.statusCode);
    }
  }

  Future<bool> downloadFile(String path, File target, int size,
      {String? digest}) async {
    final request = http.Request('GET', _resolve(path))
      ..headers.addAll(_authHeaders);
    final response =
        await _client.send(request).timeout(const Duration(seconds: 60));
    final stream = response.stream.timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      await stream.drain<void>();
      if (response.statusCode == 404) return false;
      throw WebDavException(tr('附件下载失败', 'Attachment download failed'),
          statusCode: response.statusCode);
    }
    final dir = await target.parent.createTemp('.partial-');
    final temp = File('${dir.path}/download');
    try {
      final sink = temp.openWrite();
      var received = 0;
      try {
        await sink.addStream(stream.map((bytes) {
          received += bytes.length;
          if (received > size) {
            throw FormatException(tr('附件大小不符', 'Attachment size mismatch'));
          }
          return bytes;
        }));
      } finally {
        await sink.close();
      }
      if (received != size) return false;
      if (digest != null &&
          (await sha256.bind(temp.openRead()).first).toString() != digest) {
        return false;
      }
      await temp.rename(target.path);
      return true;
    } finally {
      await dir.delete(recursive: true);
    }
  }

  Future<void> delete(String relativePath) async {
    final res = await _client
        .delete(_resolve(relativePath), headers: _authHeaders)
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 404) return;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw WebDavException(
          tr('删除远端文件失败: $relativePath',
              'Cannot delete remote file: $relativePath'),
          statusCode: res.statusCode);
    }
  }

  void close() {
    _client.close();
  }
}
