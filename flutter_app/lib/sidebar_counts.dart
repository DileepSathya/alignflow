import 'api.dart';

class SidebarCounts {
  static final _counts = Expando<Map<String, int>>();

  static int? get(Api api, String key) => _counts[api]?[key];

  static void set(Api api, String key, int value) {
    (_counts[api] ??= {})[key] = value;
  }

  static void clear(Api api) {
    _counts[api] = null;
  }
}
