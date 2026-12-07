import 'innertube_client.dart';

/// Remembers how each InnerTube client behaved so a client that just failed
/// is skipped instead of costing another timeout on every resolve.
///
/// Cooldowns are per failure kind: bot checks and rate limits come back after
/// minutes, a sign-in wall does not come back at all for anonymous traffic.
abstract final class ClientHealth {
  static final Map<String, _Entry> _entries = {};

  static const botCooldown = Duration(minutes: 20);
  static const rateLimitCooldown = Duration(minutes: 10);
  static const unknownCooldown = Duration(minutes: 3);
  static const signInCooldown = Duration(minutes: 45);
  static const _forgetAfter = Duration(hours: 6);

  static _Entry _entry(InnerTubeClient client) => _entries.putIfAbsent(client.id, () => _Entry());

  static void recordSuccess(InnerTubeClient client) {
    final entry = _entry(client)
      ..successes += 1
      ..failures = 0
      ..cooldownUntil = null;
    entry.lastSuccess = DateTime.now();
  }

  static void recordFailure(InnerTubeClient client, PlayabilityFailure failure) {
    if (failure == PlayabilityFailure.none) return recordSuccess(client);
    final entry = _entry(client)
      ..failures += 1
      ..lastFailure = DateTime.now();
    entry.cooldownUntil = DateTime.now().add(_cooldownFor(failure));
    entry.lastFailureKind = failure;
  }

  static Duration _cooldownFor(PlayabilityFailure failure) => switch (failure) {
        PlayabilityFailure.botCheck => botCooldown,
        PlayabilityFailure.rateLimited => rateLimitCooldown,
        PlayabilityFailure.loginRequired || PlayabilityFailure.ageRestricted => signInCooldown,
        _ => unknownCooldown,
      };

  static Duration? cooldownRemaining(InnerTubeClient client) {
    final until = _entries[client.id]?.cooldownUntil;
    if (until == null) return null;
    final remaining = until.difference(DateTime.now());
    return remaining.isNegative ? null : remaining;
  }

  static bool isCoolingDown(InnerTubeClient client) => cooldownRemaining(client) != null;

  static PlayabilityFailure? lastFailure(InnerTubeClient client) => _entries[client.id]?.lastFailureKind;

  /// Preferred client first, then the healthiest ones. Cooling-down clients are
  /// moved to the end instead of being dropped: when every client is cooling
  /// down it is still better to try than to fail without a request.
  static List<InnerTubeClient> order({
    InnerTubeClient? preferred,
    List<InnerTubeClient>? catalog,
    List<String>? preferredNames,
  }) {
    final clients = [...(catalog ?? innerTubeClients)];
    _prune();
    int nameRank(InnerTubeClient client) {
      if (preferredNames == null) return 0;
      final index = preferredNames.indexOf(client.id);
      return index < 0 ? preferredNames.length : index;
    }

    int score(InnerTubeClient client) {
      final entry = _entries[client.id];
      if (entry == null) return 0;
      var value = entry.successes * 10 - entry.failures * 5;
      if (entry.lastSuccess != null) value += 5;
      return value;
    }

    clients.sort((a, b) {
      final aCooling = isCoolingDown(a), bCooling = isCoolingDown(b);
      if (aCooling != bCooling) return aCooling ? 1 : -1;
      final byName = nameRank(a).compareTo(nameRank(b));
      if (byName != 0) return byName;
      return score(b).compareTo(score(a));
    });
    if (preferred != null) {
      clients.removeWhere((client) => client.id == preferred.id);
      clients.insert(0, preferred);
    }
    return clients;
  }

  static void _prune() {
    final now = DateTime.now();
    _entries.removeWhere((_, entry) {
      final seen = entry.lastFailure ?? entry.lastSuccess;
      return seen != null && now.difference(seen) > _forgetAfter && !isCoolingDownEntry(entry);
    });
  }

  static bool isCoolingDownEntry(_Entry entry) {
    final until = entry.cooldownUntil;
    return until != null && until.isAfter(DateTime.now());
  }

  static void reset() => _entries.clear();

  /// Human-readable snapshot for diagnostics screens.
  static Map<String, String> describe() => {
        for (final entry in _entries.entries)
          entry.key: [
            'ok:${entry.value.successes}',
            'fail:${entry.value.failures}',
            if (cooldownRemaining(innerTubeClients.firstWhere((c) => c.id == entry.key, orElse: () => innerTubeClients.first)) case final remaining?)
              'cool:${remaining.inSeconds}s',
          ].join(' '),
      };
}

class _Entry {
  int successes = 0;
  int failures = 0;
  DateTime? lastSuccess;
  DateTime? lastFailure;
  DateTime? cooldownUntil;
  PlayabilityFailure? lastFailureKind;
}
