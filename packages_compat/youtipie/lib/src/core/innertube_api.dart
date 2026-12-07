import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../innertube_client.dart';

/// Signed-in YouTube session: cookies plus the derived SAPISIDHASH header.
class InnerTubeSession {
  InnerTubeSession._();

  static String? cookieHeader;
  static String? sapisid;
  static String? visitorData;
  static String? accountChannelId;
  static String? accountName;
  static String? accountAvatarUrl;
  static int authUser = 0;

  static bool get isSignedIn => (sapisid?.isNotEmpty ?? false) && (cookieHeader?.isNotEmpty ?? false);

  static String? authorizationHeader() {
    final sid = sapisid;
    if (sid == null || sid.isEmpty) return null;
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final digest = sha1.convert(utf8.encode('$timestamp $sid https://www.youtube.com')).toString();
    return 'SAPISIDHASH ${timestamp}_$digest';
  }

  static Map<String, String> headers({required bool auth}) {
    final result = <String, String>{};
    final cookies = cookieHeader;
    if (cookies != null && cookies.isNotEmpty) result[HttpHeaders.cookieHeader] = cookies;
    if (auth) {
      final authorization = authorizationHeader();
      if (authorization != null) result[HttpHeaders.authorizationHeader] = authorization;
      if (authUser > 0) result['x-goog-authuser'] = '$authUser';
    }
    return result;
  }

  /// Parses a `Cookie:` request header into the pieces YouTube needs.
  static void adoptCookies(String cookies) {
    cookieHeader = cookies;
    String? valueOf(String name) {
      for (final part in cookies.split(';')) {
        final trimmed = part.trim();
        final index = trimmed.indexOf('=');
        if (index <= 0) continue;
        if (trimmed.substring(0, index) == name) return trimmed.substring(index + 1);
      }
      return null;
    }

    sapisid = valueOf('SAPISID') ?? valueOf('__Secure-3PAPISID') ?? valueOf('__Secure-1PAPISID');
  }

  static void clear() {
    cookieHeader = null;
    sapisid = null;
    accountChannelId = null;
    accountName = null;
    accountAvatarUrl = null;
    authUser = 0;
  }
}

/// Thin InnerTube transport shared by every account-scoped service.
class InnerTubeApi {
  InnerTubeApi._();

  static const webClient = InnerTubeClient(
    name: 'WEB',
    nameId: '1',
    version: '2.20261203.03.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  );

  static const musicClient = InnerTubeClient(
    name: 'WEB_REMIX',
    nameId: '67',
    version: '1.20261130.07.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  );

  static const timeout = Duration(seconds: 15);

  static Future<Map<String, dynamic>?> post(
    String endpoint,
    Map<String, Object?> body, {
    InnerTubeClient client = webClient,
    bool auth = false,
    Duration? requestTimeout,
  }) async {
    final effectiveTimeout = requestTimeout ?? timeout;
    final visitor = InnerTubeSession.visitorData ?? InnerTubeHttp.visitorData;
    final http = HttpClient()..connectionTimeout = effectiveTimeout;
    try {
      final request = await http.postUrl(Uri.parse('https://www.youtube.com/youtubei/v1/$endpoint?prettyPrint=false'));
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.userAgentHeader, client.userAgent);
      request.headers.set('x-youtube-client-name', client.nameId);
      request.headers.set('x-youtube-client-version', client.version);
      request.headers.set('origin', 'https://www.youtube.com');
      if (visitor != null) request.headers.set('x-goog-visitor-id', visitor);
      InnerTubeSession.headers(auth: auth).forEach(request.headers.set);
      request.write(
        jsonEncode({
          'context': {
            'client': {
              ...client.contextClient(),
              if (visitor != null) 'visitorData': visitor,
            },
            if (auth && InnerTubeSession.isSignedIn)
              'user': {'lockedSafetyMode': false},
            'request': {'useSsl': true},
          },
          ...body,
        }),
      );
      final response = await request.close().timeout(effectiveTimeout);
      final text = await response.transform(utf8.decoder).join().timeout(effectiveTimeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) return null;
      _rememberVisitor(decoded);
      return decoded;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static Future<Map<String, dynamic>?> getJson(String url, {Map<String, String>? headers}) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await http.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, webClient.userAgent);
      headers?.forEach(request.headers.set);
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static Future<String?> getText(String url, {Map<String, String>? headers}) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await http.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, webClient.userAgent);
      headers?.forEach(request.headers.set);
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      return response.statusCode == 200 ? text : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static Future<List<int>?> getBytes(String url, {Map<String, String>? headers}) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await http.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, webClient.userAgent);
      headers?.forEach(request.headers.set);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      return builder.toBytes();
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static Future<Map<String, dynamic>?> browse({
    String? browseId,
    String? params,
    String? continuation,
    InnerTubeClient client = webClient,
    bool auth = false,
  }) =>
      post(
        'browse',
        {
          if (browseId != null) 'browseId': browseId,
          if (params != null) 'params': params,
          if (continuation != null) 'continuation': continuation,
        },
        client: client,
        auth: auth,
      );

  static Future<Map<String, dynamic>?> next({
    String? videoId,
    String? playlistId,
    String? params,
    String? continuation,
    InnerTubeClient client = webClient,
    bool auth = false,
  }) =>
      post(
        'next',
        {
          if (videoId != null) 'videoId': videoId,
          if (playlistId != null) 'playlistId': playlistId,
          if (params != null) 'params': params,
          if (continuation != null) 'continuation': continuation,
        },
        client: client,
        auth: auth,
      );

  static Future<Map<String, dynamic>?> search(
    String query, {
    String? params,
    String? continuation,
    InnerTubeClient client = webClient,
    bool auth = false,
  }) =>
      post(
        'search',
        {
          'query': query,
          if (params != null) 'params': params,
          if (continuation != null) 'continuation': continuation,
        },
        client: client,
        auth: auth,
      );


  static Future<Map<String, dynamic>?> postJson(String url, Map<String, Object?> body) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await http.postUrl(Uri.parse(url));
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.userAgentHeader, webClient.userAgent);
      InnerTubeSession.headers(auth: InnerTubeSession.isSignedIn).forEach(request.headers.set);
      request.write(jsonEncode(body));
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static Future<List?> getJsonList(String url) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await http.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, webClient.userAgent);
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(text);
      return decoded is List ? decoded : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  /// Watch-history stats are plain GETs that only need the session cookies.
  static Future<String?> postUrlEncoded(String url, Map<String, String> fields) async {
    final http = HttpClient()..connectionTimeout = timeout;
    try {
      var target = Uri.parse(url);
      if (fields.isNotEmpty) {
        target = target.replace(queryParameters: {...target.queryParameters, ...fields});
      }
      final request = await http.getUrl(target);
      request.headers.set(HttpHeaders.userAgentHeader, webClient.userAgent);
      InnerTubeSession.headers(auth: InnerTubeSession.isSignedIn).forEach(request.headers.set);
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      return response.statusCode == 200 ? text : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  static void _rememberVisitor(Map<String, dynamic> json) {
    final context = json['responseContext'];
    if (context is! Map) return;
    final visitor = context['visitorData'];
    if (visitor is String && visitor.isNotEmpty) {
      InnerTubeSession.visitorData = visitor;
      InnerTubeHttp.visitorData = visitor;
    }
  }
}

/// JSON helpers shared by every renderer parser.
extension InnerTubeJson on Object? {
  Map<String, dynamic>? get mapOrNull => this is Map ? Map<String, dynamic>.from(this as Map) : null;

  String? get textValue {
    final node = this;
    if (node is String) return node;
    if (node is! Map) return null;
    final simple = node['simpleText'];
    if (simple is String) return simple;
    final runs = node['runs'];
    if (runs is List) {
      final buffer = StringBuffer();
      for (final run in runs) {
        if (run is Map && run['text'] is String) buffer.write(run['text']);
      }
      final text = buffer.toString();
      if (text.isNotEmpty) return text;
    }
    final content = node['content'];
    if (content is String) return content;
    return null;
  }
}

String? textOf(Object? node) => node.textValue;

/// Walks every map in a JSON tree.
Iterable<Map<String, dynamic>> walkJson(Object? node) sync* {
  if (node is Map) {
    final map = Map<String, dynamic>.from(node);
    yield map;
    for (final value in map.values) {
      yield* walkJson(value);
    }
  } else if (node is List) {
    for (final value in node) {
      yield* walkJson(value);
    }
  }
}

/// First map in the tree that carries [key].
Map<String, dynamic>? findNode(Object? root, String key) {
  for (final node in walkJson(root)) {
    final value = node[key];
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.isNotEmpty) return node;
  }
  return null;
}

/// Every map in the tree that carries [key], in document order.
List<Map<String, dynamic>> findAllNodes(Object? root, String key) {
  final result = <Map<String, dynamic>>[];
  for (final node in walkJson(root)) {
    if (node.containsKey(key)) result.add(node);
  }
  return result;
}

/// Every value stored under [key] anywhere in the tree.
List<Object?> findAllValues(Object? root, String key) {
  final result = <Object?>[];
  for (final node in walkJson(root)) {
    final value = node[key];
    if (value != null) result.add(value);
  }
  return result;
}

String? findText(Object? root, String key) {
  for (final node in walkJson(root)) {
    final value = node[key];
    final text = textOf(value);
    if (text != null && text.isNotEmpty) return text;
  }
  return null;
}

/// The continuation token YouTube embeds in a list's tail.
String? findContinuation(Object? root) {
  for (final node in walkJson(root)) {
    final renderer = node['continuationItemRenderer'];
    if (renderer is! Map) continue;
    final endpoint = renderer['continuationEndpoint'];
    if (endpoint is! Map) continue;
    final command = endpoint['continuationCommand'];
    if (command is Map && command['token'] is String) return command['token'] as String;
  }
  return null;
}
