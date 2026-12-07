/// Live state of the player-JS cipher pipeline.
///
/// [InnerTubePlayer] writes here every time it runs a player response through
/// the challenge solver, so `YoutiPie.cipher` can report what actually happened
/// instead of claiming to be prepared unconditionally.
abstract final class CipherState {
  static BaseSolverFlag solverInstalled = BaseSolverFlag.none;

  /// Player JS url from the last response that carried one.
  static String? lastPlayerUrl;

  /// `sts` (signature timestamp) from the last player response.
  static int? lastSignatureTimestamp;

  /// True when the last response needed a challenge and it could not be solved.
  static bool lastSolveFailed = false;

  /// True when the last response still contained ciphered formats.
  static bool sawCipheredFormats = false;

  static DateTime? lastPreparedAt;

  static void reset() {
    lastPlayerUrl = null;
    lastSignatureTimestamp = null;
    lastSolveFailed = false;
    sawCipheredFormats = false;
    lastPreparedAt = null;
  }
}

enum BaseSolverFlag { none, installed }
