import 'package:dart_frog/dart_frog.dart';
import 'package:test/test.dart';

import '../routes/api/conversations/index.dart' as conversations_route;
import '../routes/api/conversations/[id]/index.dart' as conversation_detail_route;
import '../routes/api/conversations/[id]/messages.dart' as messages_route;
import '../routes/api/lorebooks/index.dart' as lorebooks_route;
import '../routes/api/lorebooks/[id].dart' as lorebook_detail_route;

class _MockRequestContext implements RequestContext {
  _MockRequestContext(this._request);
  final Request _request;

  @override
  Request get request => _request;

  @override
  T read<T>() => throw UnimplementedError();

  @override
  Map<String, dynamic> get mountedAt => {};

  @override
  Map<String, String> get mountedParams => {};

  @override
  RequestContext provide<T>(T Function() create) => this;
}

void main() {
  group('Conversations & Lorebooks API Auth Guards', () {
    test('GET /api/conversations without auth returns 401', () async {
      final req = Request.get(Uri.parse('http://localhost/api/conversations'));
      final context = _MockRequestContext(req);
      final response = await conversations_route.onRequest(context);
      expect(response.statusCode, equals(401));
    });

    test('POST /api/conversations without auth returns 401', () async {
      final req = Request.post(
        Uri.parse('http://localhost/api/conversations'),
        body: '{"id":"c1"}',
      );
      final context = _MockRequestContext(req);
      final response = await conversations_route.onRequest(context);
      expect(response.statusCode, equals(401));
    });

    test('DELETE /api/conversations/[id] without auth returns 401', () async {
      final req = Request.delete(Uri.parse('http://localhost/api/conversations/c1'));
      final context = _MockRequestContext(req);
      final response = await conversation_detail_route.onRequest(context, 'c1');
      expect(response.statusCode, equals(401));
    });

    test('GET /api/conversations/[id]/messages without auth returns 401', () async {
      final req = Request.get(Uri.parse('http://localhost/api/conversations/c1/messages'));
      final context = _MockRequestContext(req);
      final response = await messages_route.onRequest(context, 'c1');
      expect(response.statusCode, equals(401));
    });

    test('GET /api/lorebooks without auth returns 401', () async {
      final req = Request.get(Uri.parse('http://localhost/api/lorebooks'));
      final context = _MockRequestContext(req);
      final response = await lorebooks_route.onRequest(context);
      expect(response.statusCode, equals(401));
    });

    test('DELETE /api/lorebooks/[id] without auth returns 401', () async {
      final req = Request.delete(Uri.parse('http://localhost/api/lorebooks/l1'));
      final context = _MockRequestContext(req);
      final response = await lorebook_detail_route.onRequest(context, 'l1');
      expect(response.statusCode, equals(401));
    });

    test('Invalid methods return 405 Method Not Allowed', () async {
      final req = Request.put(Uri.parse('http://localhost/api/conversations'));
      final context = _MockRequestContext(req);
      final response = await conversations_route.onRequest(context);
      expect(response.statusCode, equals(405));
    });
  });
}
