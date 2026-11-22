import 'network_errors.dart';
import 'api_cache.dart';

/// Shows saved data first, then the server's:
///   1. [fetch] with `cacheOnly: true` → [onData] with `fromCache: true` (instant, if anything is saved)
///   2. [fetch] with `cacheOnly: false` → [onData] with `fromCache: false`
/// Returns true when the server could not be reached (the page should say it is offline).
/// Errors other than being offline are rethrown, so the page can show them.
Future<bool> loadCachedThenFresh<T>({
  required Future<T> Function({required bool cacheOnly}) fetch,
  required void Function(T data, {required bool fromCache}) onData,
}) async {
  try {
    onData(await fetch(cacheOnly: true), fromCache: true);
  } on CacheMiss {
    // nothing saved yet
  } catch (_) {
    // a saved answer that no longer parses: wait for the server
  }
  try {
    onData(await fetch(cacheOnly: false), fromCache: false);
    return false;
  } catch (e) {
    if (isNetworkError(e)) return true;
    rethrow;
  }
}
