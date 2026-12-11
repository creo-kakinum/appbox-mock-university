import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// データの保存先（アダプタ）。画面とロジックはこの抽象だけを使う（REQ-UNI-028）。
/// - [LocalBackend]：モック。端末の中だけに保存する（外部につながらない）
/// - 本番：基本設計で決めるサーバーのAPIを実装したアダプタに差し替える
abstract class Backend {
  String get label;
  bool get shared;

  /// 全データ（コレクション名 → ID → ドキュメント）
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll();
  Future<void> put(String col, String id, Map<String, dynamic> doc);
  Future<void> delete(String col, String id);
  Future<void> clearExcept(List<String> keepCols);

  /// 他の利用者の変更を受け取る
  Stream<void> get changes;
  void dispose() {}
}

Map<String, Map<String, Map<String, dynamic>>> decodeAll(dynamic raw) {
  final out = <String, Map<String, Map<String, dynamic>>>{};
  if (raw is! Map) return out;
  raw.forEach((col, docs) {
    final m = <String, Map<String, dynamic>>{};
    if (docs is Map) {
      docs.forEach((id, d) {
        if (d is Map) m['$id'] = Map<String, dynamic>.from(d);
      });
    }
    out['$col'] = m;
  });
  return out;
}

class LocalBackend implements Backend {
  static const _key = 'unimock-db';
  final _ctl = StreamController<void>.broadcast();
  Map<String, Map<String, Map<String, dynamic>>> _data = {};

  @override
  String get label => 'この端末に保存';
  @override
  bool get shared => false;

  @override
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_key);
      _data = s == null ? {} : decodeAll(jsonDecode(s));
    } catch (_) {
      _data = {};
    }
    return _data;
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(_data));
    } catch (_) {}
  }

  @override
  Future<void> put(String col, String id, Map<String, dynamic> doc) async {
    (_data[col] ??= {})[id] = doc;
    await _save();
  }

  @override
  Future<void> delete(String col, String id) async {
    _data[col]?.remove(id);
    await _save();
  }

  @override
  Future<void> clearExcept(List<String> keepCols) async {
    _data.removeWhere((k, _) => !keepCols.contains(k));
    await _save();
  }

  @override
  Stream<void> get changes => _ctl.stream;
  @override
  void dispose() => _ctl.close();
}
