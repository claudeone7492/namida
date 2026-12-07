import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:youtube_explode_dart/src/reverse_engineering/challenges/js_challenge.dart'
    show BaseJSChallengeSolver, JSChallengeType;

/// Downloads the player JavaScript once per `assets.js` hash and keeps it in
/// memory (and on disk when a cache directory is configured).
abstract final class PlayerJsCache {
  static final Map<String, String> _memory = {};
  static Directory? _directory;

  static void configureCache(Directory directory) => _directory = directory;

  static String? peek(String url) => _memory[url];

  static Future<String?> fetch(String url, {Duration timeout = const Duration(seconds: 12)}) async {
    final cached = _memory[url];
    if (cached != null) return cached;

    final file = _fileFor(url);
    if (file != null && await file.exists()) {
      final text = await file.readAsString();
      if (text.length > 1024) {
        _memory[url] = text;
        return text;
      }
    }

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set('user-agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36');
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) return null;
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      _memory[url] = text;
      if (file != null) {
        await file.parent.create(recursive: true);
        await file.writeAsString(text);
      }
      return text;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static File? _fileFor(String url) {
    final directory = _directory;
    if (directory == null) return null;
    final hash = url.split('/player/').lastOrNull ?? url;
    final name = hash.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    return File('${directory.path}/player_$name.js');
  }

  static void clear() => _memory.clear();
}

enum _SigOpKind { reverse, splice, swap, rotate }

class _SigOp {
  const _SigOp(this.kind, this.argument);
  final _SigOpKind kind;
  final int argument;
}

/// The classic `sig` transform: a list of reverse/splice/swap operations that
/// the player JS builds from an object of one-line helpers.
class SigTransform {
  SigTransform._(this._ops);

  final List<_SigOp> _ops;

  static SigTransform? parse(String js) {
    final body = _functionBody(js);
    if (body == null) return null;
    final ops = _parseOps(js, body);
    if (ops == null || ops.isEmpty) return null;
    return SigTransform._(ops);
  }

  String apply(String input) {
    final chars = input.split('');
    for (final op in _ops) {
      switch (op.kind) {
        case _SigOpKind.reverse:
          final reversed = chars.reversed.toList();
          chars
            ..clear()
            ..addAll(reversed);
        case _SigOpKind.splice:
          if (op.argument <= 0) continue;
          chars.removeRange(0, op.argument.clamp(0, chars.length));
        case _SigOpKind.swap:
          if (chars.isEmpty) continue;
          final index = op.argument % chars.length;
          final first = chars[0];
          chars[0] = chars[index];
          chars[index] = first;
        case _SigOpKind.rotate:
          if (chars.isEmpty) continue;
          chars.add(chars.removeAt(0));
      }
    }
    return chars.join();
  }

  static String? _functionBody(String js) {
    final starters = RegExp(r'function\(\w*\)\{\w*=\w*\.split\(""\);').allMatches(js);
    for (final starter in starters) {
      final rest = js.substring(starter.end);
      final joinIndex = rest.indexOf('return ');
      if (joinIndex < 0) continue;
      final tail = rest.substring(joinIndex);
      final join = RegExp(r'^return \w+\.join\(""\)\}').firstMatch(tail);
      if (join == null) continue;
      return rest.substring(0, joinIndex);
    }
    return null;
  }

  static List<_SigOp>? _parseOps(String js, String body) {
    final call = RegExp(r'([A-Za-z0-9_$]+)\.([A-Za-z0-9_$]+)\(\w+,(\d+)\)');
    final ops = <_SigOp>[];
    for (final match in call.allMatches(body)) {
      final object = match.group(1)!;
      final method = match.group(2)!;
      final argument = int.parse(match.group(3)!);
      final kind = _classify(js, object, method);
      if (kind == null) return null;
      ops.add(_SigOp(kind, argument));
    }
    return ops;
  }

  static _SigOpKind? _classify(String js, String object, String method) {
    final objectPattern = RegExp('${RegExp.escape(object)}=\\{');
    final objectMatch = objectPattern.firstMatch(js);
    if (objectMatch == null) return null;
    final objectBody = _balanced(js, objectMatch.end - 1);
    if (objectBody == null) return null;

    final methodPattern = RegExp('${RegExp.escape(method)}:function\\(\\w+(?:,\\w+)?\\)\\{');
    final methodMatch = methodPattern.firstMatch(objectBody);
    if (methodMatch == null) return null;
    final methodBody = _balanced(objectBody, methodMatch.end - 1);
    if (methodBody == null) return null;

    if (methodBody.contains('.reverse()')) return _SigOpKind.reverse;
    if (methodBody.contains('.splice(0,')) return _SigOpKind.splice;
    if (methodBody.contains('%') && methodBody.contains('[0]')) return _SigOpKind.swap;
    if (methodBody.contains('.push(') && methodBody.contains('.shift(')) return _SigOpKind.rotate;
    if (methodBody.contains('.push(') && methodBody.contains('[0]')) return _SigOpKind.rotate;
    return null;
  }

  /// Returns the `{...}` block that starts at [braceIndex], inclusive.
  static String? _balanced(String source, int braceIndex) {
    if (braceIndex < 0 || braceIndex >= source.length || source[braceIndex] != '{') return null;
    var depth = 0;
    for (var i = braceIndex; i < source.length; i++) {
      final char = source[i];
      if (char == '{') depth++;
      if (char == '}') {
        depth--;
        if (depth == 0) return source.substring(braceIndex, i + 1);
      }
    }
    return null;
  }
}

/// Solves `sig` locally from the player JavaScript and forwards `n` to a real
/// JS engine ([delegate]) when one is installed.
class LocalSigChallengeSolver extends BaseJSChallengeSolver {
  LocalSigChallengeSolver({BaseJSChallengeSolver? delegate}) : _delegate = delegate;

  final BaseJSChallengeSolver? _delegate;
  final Map<String, SigTransform?> _transforms = {};

  bool get hasJsEngine => _delegate != null;

  Future<SigTransform?> _transformFor(String playerUrl) async {
    if (_transforms.containsKey(playerUrl)) return _transforms[playerUrl];
    final js = await PlayerJsCache.fetch(playerUrl);
    final transform = js == null ? null : SigTransform.parse(js);
    _transforms[playerUrl] = transform;
    return transform;
  }

  @override
  Future<Map<String, String?>> solveBulk(String playerUrl, Map<JSChallengeType, List<String>> requests) async {
    final results = <String, String?>{};

    final sigChallenges = requests[JSChallengeType.sig] ?? const <String>[];
    if (sigChallenges.isNotEmpty) {
      final transform = await _transformFor(playerUrl);
      final delegate = _delegate;
      if (transform == null && delegate != null) {
        // Modern players ship ES6 bundles where the old `split("")` shape is
        // gone; hand the whole request to the JS engine instead.
        results.addAll(await delegate.solveBulk(playerUrl, {JSChallengeType.sig: sigChallenges}));
      } else {
        for (final challenge in sigChallenges) {
          results[challenge] = transform?.apply(challenge);
        }
      }
    }

    final nChallenges = requests[JSChallengeType.n] ?? const <String>[];
    final delegate = _delegate;
    if (nChallenges.isNotEmpty && delegate != null) {
      results.addAll(await delegate.solveBulk(playerUrl, {JSChallengeType.n: nChallenges}));
    }
    return results;
  }

  @override
  Future<String> solve(String playerUrl, JSChallengeType type, String challenge) async {
    if (type == JSChallengeType.sig) {
      final transform = await _transformFor(playerUrl);
      final solved = transform?.apply(challenge);
      if (solved == null) throw StateError('sig transform unavailable for $playerUrl');
      return solved;
    }
    final delegate = _delegate;
    if (delegate == null) throw StateError('n challenge needs a JavaScript engine');
    return delegate.solve(playerUrl, type, challenge);
  }
}
