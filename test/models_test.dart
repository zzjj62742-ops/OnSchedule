import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onschedule/models/attachment_item.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/services/sync_service.dart';
import 'package:onschedule/services/webdav_client.dart';

void main() {
  group('RepeatRule', () {
    test('daily advances by 1 day', () {
      final base = DateTime(2026, 5, 1, 9, 30);
      expect(
          RepeatRule.daily.nextOccurrence(base), DateTime(2026, 5, 2, 9, 30));
    });

    test('weekdays skips Saturday and Sunday', () {
      // 2026-05-01 is Friday
      final friday = DateTime(2026, 5, 1, 9, 0);
      expect(
        RepeatRule.weekdays.nextOccurrence(friday),
        DateTime(2026, 5, 4, 9, 0),
      );
    });

    test('monthly clamps end-of-month dates safely', () {
      final jan31 = DateTime(2026, 1, 31, 10, 0);
      expect(
        RepeatRule.monthly.nextOccurrence(jan31),
        DateTime(2026, 2, 28, 10, 0),
      );
    });
  });

  group('AttachmentItem', () {
    test('detects common image extensions', () {
      expect(AttachmentItem.detectIsImage('photo.JPG'), isTrue);
      expect(AttachmentItem.detectIsImage('screenshot.png'), isTrue);
      expect(AttachmentItem.detectIsImage('report.pdf'), isFalse);
    });
  });

  group('SyncService.mergeByUpdatedAt', () {
    test('keeps newer version across local and remote', () {
      final t1 = DateTime.utc(2026, 5, 1, 10, 0);
      final t2 = DateTime.utc(2026, 5, 1, 12, 0);

      final local = [
        TaskItem(
          id: 'a',
          listId: 'inbox',
          title: 'Local Old',
          createdAt: t1,
          updatedAt: t1,
        ),
        TaskItem(
          id: 'b',
          listId: 'inbox',
          title: 'Local New',
          createdAt: t1,
          updatedAt: t2,
        ),
      ];
      final remote = [
        TaskItem(
          id: 'a',
          listId: 'inbox',
          title: 'Remote New',
          createdAt: t1,
          updatedAt: t2,
        ),
        TaskItem(
          id: 'b',
          listId: 'inbox',
          title: 'Remote Old',
          createdAt: t1,
          updatedAt: t1,
        ),
      ];

      final merged = SyncService.mergeByUpdatedAt<TaskItem>(
        local: local,
        remote: remote,
        getId: (e) => e.id,
        getUpdatedAt: (e) => e.updatedAt,
      );

      final byId = {for (final m in merged) m.id: m};
      expect(byId['a']!.title, 'Remote New');
      expect(byId['b']!.title, 'Local New');
    });
  });

  group('WebDavClient optimistic locking', () {
    test('sends If-Match header and throws WebDavException(412) on conflict',
        () async {
      String? capturedIfMatch;
      final mockClient = MockClient((request) async {
        capturedIfMatch = request.headers['If-Match'];
        return http.Response('Precondition Failed', 412);
      });

      final client = WebDavClient(
        baseUrl: 'https://dav.example.com/dav/',
        username: 'user',
        password: 'pwd',
        client: mockClient,
      );

      await expectLater(
        client.uploadBytes(
          'OnSchedule/sync_data.json',
          Uint8List.fromList([1, 2, 3]),
          ifMatch: '"etag-v1"',
        ),
        throwsA(
          isA<WebDavException>().having((e) => e.statusCode, 'statusCode', 412),
        ),
      );
      expect(capturedIfMatch, '"etag-v1"');
      client.close();
    });
  });
}
