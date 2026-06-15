import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class CacheService {
  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static SharedPreferences get prefs {
    if (_prefs == null) throw Exception('CacheService not initialized');
    return _prefs!;
  }

  // ── Generic helpers ───────────────────────────────────────────────────────
  static Future<void> setJson(String key, Map<String, dynamic> value) async {
    await prefs.setString(key, jsonEncode(value));
  }

  static Map<String, dynamic>? getJson(String key) {
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setJsonList(
    String key,
    List<Map<String, dynamic>> value,
  ) async {
    await prefs.setString(key, jsonEncode(value));
  }

  static List<Map<String, dynamic>> getJsonList(String key) {
    final raw = prefs.getString(key);
    if (raw == null) return [];
    try {
      return List<Map<String, dynamic>>.from(jsonDecode(raw));
    } catch (_) {
      return [];
    }
  }

  static Future<void> setString(String key, String value) async =>
      prefs.setString(key, value);

  static String? getString(String key) => prefs.getString(key);

  static Future<void> clear() async => prefs.clear();

  // ── Named cache keys ──────────────────────────────────────────────────────
  static const kProfile = 'profile';
  static const kStation = 'station';
  static const kPunch = 'punch_today';
  static const kOdList = 'od_list';
  static const kOdPending = 'od_pending_approvals';
  static const kCacheTime = 'cache_time_';

  // ── Cache freshness check (10 min TTL) ───────────────────────────────────
  static Future<void> stampTime(String key) async {
    await prefs.setInt(
      '$kCacheTime$key',
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  static bool isStale(String key, {int ttlMinutes = 10}) {
    final ts = prefs.getInt('$kCacheTime$key');
    if (ts == null) return true;
    final age = DateTime.now().millisecondsSinceEpoch - ts;
    return age > ttlMinutes * 60 * 1000;
  }

  // ── Profile ───────────────────────────────────────────────────────────────
  static Future<void> saveProfile({
    required String empcode,
    required String empname,
    required String designation,
    required String department,
  }) async {
    await setJson(kProfile, {
      'empcode': empcode,
      'empname': empname,
      'designation': designation,
      'department': department,
    });
    await stampTime(kProfile);
  }

  static Map<String, dynamic>? getProfile() => getJson(kProfile);

  // ── Station ───────────────────────────────────────────────────────────────
  static Future<void> saveStation({
    required String stationName,
    required String division,
    required double distance,
  }) async {
    await setJson(kStation, {
      'station_name': stationName,
      'division': division,
      'distance': distance,
    });
    await stampTime(kStation);
  }

  static Map<String, dynamic>? getStation() => getJson(kStation);

  // ── Punch ─────────────────────────────────────────────────────────────────
  static Future<void> savePunch({String? punchIn, String? punchOut}) async {
    await setJson(kPunch, {
      'punch_in': punchIn,
      'punch_out': punchOut,
      'date': DateTime.now().toIso8601String().substring(0, 10),
    });
    await stampTime(kPunch);
  }

  static Map<String, dynamic>? getPunch() {
    final data = getJson(kPunch);
    if (data == null) return null;
    // Invalidate if not today
    final savedDate = data['date'] as String?;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (savedDate != today) return null;
    return data;
  }

  // ── OD List ───────────────────────────────────────────────────────────────
  static Future<void> saveOdList(List<Map<String, dynamic>> list) async {
    await setJsonList(kOdList, list);
    await stampTime(kOdList);
  }

  static List<Map<String, dynamic>> getOdList() => getJsonList(kOdList);

  // ── OD Pending Approvals ──────────────────────────────────────────────────
  static Future<void> saveOdPending(List<Map<String, dynamic>> list) async {
    await setJsonList(kOdPending, list);
    await stampTime(kOdPending);
  }

  static List<Map<String, dynamic>> getOdPending() => getJsonList(kOdPending);
}
