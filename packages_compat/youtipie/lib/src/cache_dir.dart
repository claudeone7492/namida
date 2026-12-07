/// Root directory for every on-disk entry the backend writes.
///
/// Kept in its own library so the cache classes can read it without importing
/// the service layer that depends on them.
abstract final class CacheDirectory {
  static String? path;
}
