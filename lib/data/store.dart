import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ai/ai_engine.dart';
import 'backend.dart';
import 'master.dart';

typedef Doc = Map<String, dynamic>;

Doc asDoc(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<dynamic> asList(dynamic v) {
  if (v is List) return v.where((e) => e != null).toList();
  if (v is Map) {
    final ks = v.keys.map((k) => '$k').toList()..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
    return ks.map((k) => v[k]).where((e) => e != null).toList();
  }
  return [];
}

int asInt(dynamic v, [int d = 0]) => v is num ? v.toInt() : (int.tryParse('$v') ?? d);

// ---------- 日時の表示（日本時間） ----------
DateTime jst(int t) => DateTime.fromMillisecondsSinceEpoch(t, isUtc: true).add(const Duration(hours: 9));
String _p(int n) => n.toString().padLeft(2, '0');
String fmtMd(int t) {
  final d = jst(t);
  return '${d.month}/${d.day}(${'月火水木金土日'[d.weekday - 1]})';
}

String fmtHm(int t) {
  final d = jst(t);
  return '${_p(d.hour)}:${_p(d.minute)}';
}

String fmtYmd(int t) {
  final d = jst(t);
  return '${d.year}/${_p(d.month)}/${_p(d.day)}';
}

String fmtDt(int t) => '${fmtMd(t)} ${fmtHm(t)}';
String dateKey(int t) {
  final d = jst(t);
  return '${d.year}-${_p(d.month)}-${_p(d.day)}';
}

int parseDateKey(String k) => DateTime.parse('${k}T00:00:00Z').millisecondsSinceEpoch - 9 * hourMs;
String dur(int ms) {
  if (ms < 0) ms = 0;
  final m = ms ~/ minMs;
  if (m < 60) return '$m分';
  final h = m ~/ 60;
  return h < 48 ? '$h時間${m % 60}分' : '${h ~/ 24}日${h % 24}時間';
}

final RegExp humanCheck = RegExp(r'履修|単位|学費|授業料|延納|奨学金|卒業要件');

class CsvCheck {
  final List<String> errors;
  final List<Student> rows, add, del;
  final List<List<Student>> chg;
  CsvCheck(this.errors, this.rows, this.add, this.chg, this.del);
}

class AppStore extends ChangeNotifier {
  AppStore(this.backend);
  final Backend backend;
  final AiEngine ai = AiEngine();
  static const cols = ['notices', 'reads', 'consults', 'kb', 'fb', 'audit', 'acct', 'subs', 'meta', 'staff', 'lock', 'mail', 'resv', 'att', 'lib', 'cert', 'cpn', 'cpdef', 'svy', 'ans', 'riskc', 'mood', 'gnote', 'evt', 'pev', 'memo', 'oh', 'snote', 'kintai', 'frsv', 'safety', 'conf', 'trip', 'kk', 'oc', 'ocx', 'occap', 'ocmsg'];
  final Map<String, Map<String, Doc>> d = {for (final c in cols) c: <String, Doc>{}};
  final List<Student> roster0 = buildRoster0();
  final int loadAt = DateTime.now().millisecondsSinceEpoch;
  final ValueNotifier<int> clock = ValueNotifier<int>(0);
  bool ready = false;
  // 端末の状態（モックで再現）
  String? currentStudent; // いま学生アプリを開いている学生
  bool offline = false;
  int? offlineAt;
  bool locked = false;
  String? error;
  int _seq = 0;
  Timer? _t;
  StreamSubscription<void>? _sub;

  Future<void> init() async {
    await _reload();
    _sub = backend.changes.listen((_) => _reload());
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      clock.value = now();
      if (clock.value ~/ 1000 % 3 == 0) tick();
    });
  }

  Future<void> _reload() async {
    try {
      final all = await backend.loadAll();
      for (final c in cols) {
        d[c] = all[c] ?? <String, Doc>{};
      }
      error = null;
    } catch (e) {
      error = 'データを読み込めませんでした（$e）';
    }
    ready = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _t?.cancel();
    _sub?.cancel();
    backend.dispose();
    super.dispose();
  }

  Map<String, Doc> col(String c) => d[c]!;
  void put(String c, String id, Doc doc) {
    d[c]![id] = doc;
    notifyListeners();
    backend.put(c, id, doc).catchError((Object e) {
      error = '保存に失敗しました（$e）';
      notifyListeners();
    });
  }

  void del(String c, String id) {
    d[c]!.remove(id);
    notifyListeners();
    backend.delete(c, id).catchError((Object e) {});
  }

  String uid(String p) => '$p${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${(_seq++).toRadixString(36)}';

  // ---------- 模擬時刻 ----------
  Doc? get sim => d['meta']!['sim'];
  int now() {
    final m = sim;
    final real = DateTime.now().millisecondsSinceEpoch;
    if (m == null) return baseTime + (real - loadAt);
    return asInt(m['base']) + asInt(m['adv']) + (real - asInt(m['resetAt']));
  }

  int get termsVer => asInt(sim?['terms'], 1);
  String get termsNote => '${sim?['termsNote'] ?? ''}';
  String get scenarioName => '${sim?['scenario'] ?? '標準（未初期化）'}';

  void advance(int ms) {
    final m = sim ?? {'base': baseTime, 'adv': 0, 'resetAt': loadAt, 'scenario': '標準', 'terms': 1};
    put('meta', 'sim', {...m, 'adv': asInt(m['adv']) + ms});
    audit('システム', '模擬時刻を進める', '模擬時刻', '', dur(ms));
  }

  // ---------- 参照 ----------
  List<Student> get roster {
    final r = d['meta']!['roster'];
    if (r == null) return roster0;
    return asList(r['list']).map((e) => Student.fromJson(asDoc(e))).toList();
  }

  Student? stu(String? id) {
    for (final s in roster) {
      if (s.id == id) return s;
    }
    return null;
  }

  bool alive(String id) => asDoc(d['acct']![id])['deleted'] != true;
  Doc acct(String sid) => asDoc(d['acct']![sid]);

  List<Doc> get notices {
    final m = <String, Doc>{for (final n in notices0()) n['id'] as String: n};
    d['notices']!.forEach((k, v) => m[k] = v);
    final l = m.values.toList()..sort((a, b) => asInt(b['createdAt']).compareTo(asInt(a['createdAt'])));
    return l;
  }

  Doc? notice(String id) {
    for (final n in notices) {
      if (n['id'] == id) return n;
    }
    return null;
  }

  List<Student> targets(Doc t) {
    final fac = '${t['fac'] ?? ''}', year = '${t['year'] ?? ''}', course = '${t['course'] ?? ''}';
    final c = courseById(course);
    return roster.where((s) => alive(s.id) && (fac.isEmpty || s.fac == fac) && (year.isEmpty || '${s.year}' == year) && (course.isEmpty || (c != null && isEnrolled(s, c)))).toList();
  }

  List<String> recips(Doc n) => n['recipients'] != null ? asList(n['recipients']).map((e) => '$e').toList() : targets(asDoc(n['target'])).map((s) => s.id).toList();
  bool isRead(Doc n, String sid) => d['reads']!.containsKey('${n['id']}__$sid');
  double readRate(Doc n) {
    final r = recips(n);
    if (r.isEmpty) return 0;
    return r.where((s) => isRead(n, s)).length / r.length;
  }

  bool submitted(Doc a, String sid) => d['subs']!.containsKey('${a['id']}__$sid');

  List<Doc> get kbAll {
    final m = <String, Doc>{for (final k in kb0) '${k['id']}__v${k['ver']}': k};
    d['kb']!.forEach((k, v) => m[k] = v);
    return m.values.toList();
  }

  List<Doc> get kbLive {
    final t = now();
    final best = <String, Doc>{};
    for (final k in kbAll) {
      if (asInt(k['pub']) <= t && (best[k['id']] == null || asInt(best[k['id']]!['ver']) < asInt(k['ver']))) best['${k['id']}'] = k;
    }
    return best.values.toList();
  }

  Doc? kbGet(String key) {
    for (final k in kbAll) {
      if ('${k['id']}__v${k['ver']}' == key) return k;
    }
    return null;
  }

  void audit(String who, String action, String target, String before, String after) =>
      put('audit', uid('L'), {'at': now(), 'who': who, 'action': action, 'target': target, 'before': before, 'after': after});
  void mail(String to, String subject) => put('mail', uid('M'), {'at': now(), 'to': to, 'subject': subject});

  // ---------- 定期処理 ----------
  void tick() {
    if (!ready) return;
    final t = now();
    escalate();
    classReminder(t);
    researchTick(t);
    // 図書館の返却期限のお知らせ
    for (final sid in loan0.keys) {
      if (!alive(sid)) continue;
      for (final l in loans(sid)) {
        final id = 'LIB_${sid}_${l.book.id}_${l.due}';
        if (t >= l.due - dayMs && !d['notices']!.containsKey(id)) {
          final late = l.due < t;
          put('notices', id, {
            'id': id,
            'type': 'notice',
            'title': late ? '【図書館】返却期限を過ぎています' : '【図書館】返却期限が近づいています',
            'body': '「${l.book.title}」の返却期限は${fmtMd(l.due)}です。${late ? '速やかに返却してください。' : '延長はアプリの「図書館」からできます。'}',
            'important': false,
            'recipients': [sid],
            'createdAt': t > baseTime - dayMs ? t : baseTime - dayMs,
            'by': '図書館',
          });
        }
      }
    }
    for (final a in notices.where((n) => n['type'] == 'assign')) {
      final due = asInt(a['due']);
      final rid = 'R_${a['id']}';
      if (t >= due - 24 * hourMs && t < due && !d['notices']!.containsKey(rid)) {
        final r = targets(asDoc(a['target'])).where((s) => !submitted(a, s.id)).map((s) => s.id).toList();
        put('notices', rid, {'id': rid, 'type': 'remind', 'title': '【締切まで24時間】${a['title']}', 'body': '締切は${fmtDt(due)}です。まだ提出が確認できていません。', 'important': false, 'courseId': a['courseId'], 'recipients': r, 'createdAt': t, 'by': '定期処理'});
      }
    }
    for (final e in d['acct']!.entries.toList()) {
      final a = e.value;
      if (a['deleteReq'] != null && a['deleted'] != true && t >= asInt(a['deleteReq']) + 3 * dayMs) {
        final sid = e.key;
        put('acct', sid, {'deleted': true, 'deletedAt': t});
        for (final k in d['reads']!.keys.where((k) => k.endsWith('__$sid')).toList()) {
          del('reads', k);
        }
        for (final c in d['consults']!.entries.where((c) => c.value['sid'] == sid).toList()) {
          del('consults', c.key);
        }
        mail('$sid@st.sakura.example', 'アカウント削除完了のお知らせ');
        audit('定期処理', 'アカウント削除', sid, '削除申請中', '削除済み');
      }
    }
  }

  // ---------- 学生 ----------
  List<Doc> myNotices(String sid) => notices.where((n) => asInt(n['createdAt']) <= now()).where((n) => recips(n).contains(sid) || asList(n['renotify']).any((r) => asList(asDoc(r)['sids']).contains(sid))).toList();
  List<Doc> myAssign(String sid) {
    final l = notices.where((n) => n['type'] == 'assign' && targets(asDoc(n['target'])).any((s) => s.id == sid)).toList();
    l.sort((a, b) => asInt(a['due']).compareTo(asInt(b['due'])));
    return l;
  }

  void markRead(Doc n, String sid) {
    if (!isRead(n, sid)) put('reads', '${n['id']}__$sid', {'at': now(), 'sid': sid, 'nid': n['id']});
  }

  void consent(String sid) => put('acct', sid, {...acct(sid), 'consentVer': termsVer, 'consentAt': now()});
  void setNotif(String sid, bool granted) => put('acct', sid, {...acct(sid), 'notif': granted ? 'granted' : 'denied'});
  void requestDelete(String sid) {
    put('acct', sid, {...acct(sid), 'deleteReq': now()});
    audit(sid, 'アカウント削除申請', '学生アカウント', '', '削除申請中');
  }

  int weekStart() {
    final t = now();
    final wd = jst(t).weekday - 1;
    return parseDateKey(dateKey(t)) - wd * dayMs;
  }

  /// 指定曜日の授業が休講か・教室変更があるか
  ({bool cancelled, String room, bool moved}) slotState(Course c, int day) {
    final dk = dateKey(weekStart() + day * dayMs);
    var x = false, room = c.room, mod = false;
    for (final n in notices) {
      if (n['courseId'] != c.id || n['date'] != dk || asInt(n['createdAt']) > now()) continue;
      if (n['type'] == 'cancel') x = true;
      if (n['type'] == 'room' && n['room'] != null) {
        room = '${n['room']}';
        mod = true;
      }
    }
    return (cancelled: x, room: room, moved: mod);
  }

  int qrWin() => now() ~/ 60000;
  String qrToken(String sid, int w) => 'UNI1.$sid.$w.${fnv('$sid:$w:gate-secret').toRadixString(36)}';
  String verifyQr(String tok) {
    final p = tok.trim().split('.');
    if (p.length != 4 || p[0] != 'UNI1') return '✖ 認証NG：形式が正しくありません';
    if (p[3] != fnv('${p[1]}:${p[2]}:gate-secret').toRadixString(36)) return '✖ 認証NG：署名が一致しません';
    if (int.tryParse(p[2]) != qrWin()) return '✖ 認証NG：有効期限切れのQRです（撮影画像・古い画面の可能性）';
    return '✔ 認証OK：${p[1]} ${stu(p[1])?.name ?? ''}';
  }

  // ---------- AI相談 ----------
  List<MapEntry<String, Doc>> myConsults(String sid) {
    final l = d['consults']!.entries.where((e) => e.value['sid'] == sid).toList();
    l.sort((a, b) => asInt(b.value['createdAt']).compareTo(asInt(a.value['createdAt'])));
    return l;
  }

  String redact(String q, String sid) {
    var r = q.replaceAll(RegExp(r'S\d{2}[A-Z]\d{4}'), '［学籍番号］');
    final s = stu(sid);
    if (s != null) {
      for (final part in [s.name, ...s.name.split(' ')]) {
        if (part.length > 1) r = r.replaceAll(part, '［氏名］');
      }
    }
    return r;
  }

  /// 質問を送り、AIの回答を会話に追加する。会話IDを返す。
  /// [onThinking] で会話IDを、[onText] で表示中の回答文（1文字ずつ増える）を画面に渡す。
  Future<String> ask(String sid, String? chatId, String q, {void Function(String id)? onThinking, void Function(String text)? onText}) async {
    final id = (chatId != null && d['consults']!.containsKey(chatId)) ? chatId : uid('Q');
    final c = d['consults']![id] ?? {'sid': sid, 'createdAt': now(), 'status': 'ai', 'msgs': <dynamic>[]};
    final before = asList(c['msgs']).map(asDoc).toList();
    final history = before.where((m) => m['role'] == 'u' || m['role'] == 'a').map((m) => {'role': '${m['role']}', 'text': m['role'] == 'u' ? redact('${m['text']}', sid) : '${m['text']}'}).toList();
    String? prevKey;
    for (final m in before.reversed) {
      if (m['role'] == 'a' && asList(m['refs']).isNotEmpty) {
        prevKey = '${asList(m['refs']).first}';
        break;
      }
    }
    put('consults', id, {...c, 'msgs': [...before, {'role': 'u', 'text': q, 'at': now()}]});
    onThinking?.call(id);
    final sw = Stopwatch()..start();
    final safe = redact(q, sid);
    final r = await ai.answer(safe, kbLive, history: history, prevKey: prevKey);
    // 「入力中…」の間（考えている時間）
    final think = 700 + (safe.length * 30 > 1100 ? 1100 : safe.length * 30);
    final rest = think - sw.elapsedMilliseconds;
    if (rest > 0) await Future<void>.delayed(Duration(milliseconds: rest));
    final human = r.kind != 'chat' && (humanCheck.hasMatch(q) || ['履修', '学費', '奨学金'].contains(r.theme));
    var text = r.answer;
    if (r.engine == 'rule') {
      text += human ? closingHuman : (r.found && r.kind != 'chat' ? closings[before.length % 3] : '');
    } else if (human && !text.contains('窓口')) {
      text += closingHuman;
    }
    final firstMs = sw.elapsedMilliseconds;
    // 1文字ずつ表示する
    for (var i = 1; i <= text.length; i += 2) {
      onText?.call(text.substring(0, i));
      await Future<void>.delayed(const Duration(milliseconds: 24));
    }
    onText?.call(text);
    final cur = d['consults']![id]!;
    put('consults', id, {
      ...cur,
      'theme': cur['theme'] ?? r.theme,
      'sent': safe,
      'msgs': [
        ...asList(cur['msgs']),
        {'role': 'a', 'text': text, 'refs': r.refs, 'found': r.found, 'human': human, 'kind': r.kind, 'sugg': r.sugg, 'ms': firstMs, 'engine': r.engine, 'at': now()}
      ]
    });
    return id;
  }

  void setHelpful(String id, int index, bool ok) {
    final c = d['consults']![id];
    if (c == null) return;
    final msgs = asList(c['msgs']).map(asDoc).toList();
    if (index < msgs.length) msgs[index] = {...msgs[index], 'helpful': ok};
    put('consults', id, {...c, 'msgs': msgs, 'resolved': ok});
  }

  /// 根拠が見つからなかった質問（FAQ追加の候補）
  List<String> unansweredQuestions() {
    final out = <String>[];
    for (final c in d['consults']!.values) {
      final msgs = asList(c['msgs']).map(asDoc).toList();
      for (var i = 0; i < msgs.length; i++) {
        final m = msgs[i];
        if (m['role'] == 'a' && m['found'] != true && m['kind'] != 'chat') {
          for (var j = i - 1; j >= 0; j--) {
            if (msgs[j]['role'] == 'u') {
              out.add('${msgs[j]['text']}');
              break;
            }
          }
        }
      }
    }
    return out;
  }

  String deptFor(String? theme) => ['履修', '授業', '試験', '証明書'].contains(theme) ? '教務課' : '学生課';
  String handoff(String id) {
    final c = d['consults']![id]!;
    final dept = deptFor(c['theme'] as String?);
    final ticket = 'U-${1000 + fnv(id) % 9000}';
    put('consults', id, {
      ...c,
      'status': 'handoff',
      'dept': dept,
      'ticket': ticket,
      'handoffAt': now(),
      'msgs': [...asList(c['msgs']), {'role': 'sys', 'text': '$deptに会話の履歴を引き継ぎました（受付番号 $ticket）', 'at': now()}]
    });
    return ticket;
  }

  List<int> slots() {
    final out = <int>[];
    final t0 = parseDateKey(dateKey(now()));
    for (var i = 1; out.length < 15 && i < 10; i++) {
      final day = t0 + i * dayMs;
      final w = jst(day).weekday;
      if (w >= 6) continue;
      for (final h in [10, 11, 13, 14, 15]) {
        out.add(day + h * hourMs);
      }
    }
    return out;
  }

  bool slotTaken(String dept, int t, String cid) {
    final r = d['resv']!['${dept}_$t'];
    return r != null && r['cid'] != cid;
  }

  void reserve(String cid, int t) {
    final c = d['consults']![cid]!;
    if (c['resv'] != null) del('resv', '${c['dept']}_${c['resv']}');
    put('resv', '${c['dept']}_$t', {'cid': cid});
    put('consults', cid, {...c, 'resv': t});
  }

  // ---------- 管理Web ----------
  List<Staff> get staffList => staff0.map((s) {
        final o = d['staff']![s.email];
        return o == null ? s : s.copyWith(role: o['role'] as String?, mfa: o['mfa'] as bool?);
      }).toList();
  Staff? staffBy(String? email) {
    for (final s in staffList) {
      if (s.email == email) return s;
    }
    return null;
  }

  String lockKey(String email) => email.replaceAll(RegExp(r'[@.]'), '_');
  String mfaCode(String email, [int off = 0]) => (fnv('$email:${now() ~/ 30000 + off}') % 1000000).toString().padLeft(6, '0');
  bool mfaOk(String email, String code) => code.trim() == mfaCode(email) || code.trim() == mfaCode(email, -1);

  /// ログインの1段目。成功なら null、失敗なら表示するメッセージ。
  String? passwordLogin(String email, String pw) {
    final lk = lockKey(email);
    final l = d['lock']![lk] ?? {'fails': 0};
    final until = asInt(l['until']);
    if (until > now()) return 'アカウントはロックされています。${fmtHm(until)}以降に再度お試しください（模擬時刻）';
    final s = staffBy(email);
    if (s == null || pw != staffPassword) {
      if (s == null) return 'メールアドレスまたはパスワードが違います';
      final f = (until != 0 && until <= now() ? 0 : asInt(l['fails'])) + 1;
      if (f >= 5) {
        put('lock', lk, {'fails': f, 'until': now() + 30 * minMs});
        audit('システム', 'アカウントロック', email, '', '30分（$f回失敗）');
        return 'パスワードを5回続けて誤ったため、30分間ロックしました';
      }
      put('lock', lk, {'fails': f});
      return 'メールアドレスまたはパスワードが違います（$f回目）';
    }
    del('lock', lk);
    return null;
  }

  void setupMfa(String email) {
    put('staff', email, {...asDoc(d['staff']![email]), 'mfa': true});
    audit(email, '多要素認証の設定', email, '未設定', '設定済み');
  }

  List<MapEntry<String, Doc>> inbox(Staff m, {bool openOnly = false}) {
    final l = d['consults']!.entries.where((e) => e.value['status'] != 'ai' && (e.value['dept'] == m.dept || m.role == 'システム管理者') && (!openOnly || e.value['status'] == 'handoff')).toList();
    l.sort((a, b) {
      final sa = a.value['status'] == 'handoff' ? 0 : 1, sb = b.value['status'] == 'handoff' ? 0 : 1;
      if (sa != sb) return sa - sb;
      return asInt(a.value['handoffAt']).compareTo(asInt(b.value['handoffAt']));
    });
    return l;
  }

  void reply(Staff m, String id, String text) {
    final c = d['consults']![id]!;
    final msgs = asList(c['msgs']);
    put('consults', id, {...c, 'status': 'answered', 'answeredAt': now(), 'msgs': [...msgs, {'role': 's', 'dept': c['dept'], 'text': text, 'at': now(), 'by': m.name}]});
    final nid = 'RP_${id}_${msgs.length}';
    put('notices', nid, {'id': nid, 'type': 'reply', 'consultId': id, 'title': '${c['dept']}から相談の回答があります（${c['ticket']}）', 'body': text, 'important': false, 'recipients': [c['sid']], 'createdAt': now(), 'by': c['dept']});
    audit(m.name, '相談に回答', '${c['ticket']}', '未対応', '回答済み');
  }

  String sendNotice(Staff m, Doc draft) {
    final id = uid('N');
    final at = asInt(draft['at']) > now() ? asInt(draft['at']) : now();
    put('notices', id, {...draft, 'id': id, 'createdAt': at, 'pushedAt': at + 1500, 'scheduled': at > now(), 'by': m.dept, 'byEmail': m.email});
    audit(m.name, '配信', '${draft['title']}', '', '${typeLabel[draft['type']]}・${asList(draft['recipients']).length}人');
    return id;
  }

  int renotify(Staff m, Doc n) {
    final un = recips(n).where((s) => !isRead(n, s)).toList();
    final base = d['notices']![n['id']] ?? n;
    put('notices', '${n['id']}', {...base, 'renotify': [...asList(n['renotify']), {'at': now(), 'sids': un}]});
    audit(m.name, '再通知', '${n['title']}', '', '未読${un.length}人');
    return un.length;
  }

  void kbSave(Staff m, String? fromKey, Doc fields) {
    final old = fromKey == null ? null : kbGet(fromKey);
    final id = old != null ? '${old['id']}' : 'K${(13 + d['kb']!.length).toString().padLeft(2, '0')}';
    final ver = old == null ? 1 : kbAll.where((k) => k['id'] == id).map((k) => asInt(k['ver'])).reduce((a, b) => a > b ? a : b) + 1;
    put('kb', '${id}__v$ver', {...fields, 'id': id, 'ver': ver, 'by': m.name});
    audit(m.name, old == null ? '規程・FAQの登録' : '規程・FAQの改訂', '$id 第$ver版', old == null ? '' : '${old['body']}', '${fields['body']}');
  }

  CsvCheck checkCsv(String txt) {
    final lines = txt.trim().split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
    final errors = <String>[];
    final rows = <Student>[];
    if (lines.isEmpty) return CsvCheck(['CSVが空です'], [], [], [], []);
    if (lines.first.split(',').map((s) => s.trim()).join(',') != '学籍番号,氏名,学部,学年,履修科目') errors.add('1行目の見出しが「学籍番号,氏名,学部,学年,履修科目」と一致しません');
    final seen = <String>{};
    for (var i = 1; i < lines.length; i++) {
      final c = lines[i].split(',').map((s) => s.trim()).toList();
      final n = i + 1;
      if (c.length != 5) {
        errors.add('$n行目：列の数が5ではありません');
        continue;
      }
      if (!RegExp(r'^S\d{2}[EJI]\d{4}$').hasMatch(c[0])) errors.add('$n行目：学籍番号「${c[0]}」の形式が正しくありません（例：S26E2001）');
      if (!seen.add(c[0])) errors.add('$n行目：学籍番号「${c[0]}」が重複しています');
      if (c[1].isEmpty) errors.add('$n行目：氏名が空です');
      if (!faculties.contains(c[2])) errors.add('$n行目：学部「${c[2]}」は登録されていません');
      if (!RegExp(r'^[1-4]$').hasMatch(c[3])) errors.add('$n行目：学年は1〜4で入力してください');
      final enr = c[4].split(';').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      for (final e in enr) {
        if (courseById(e) == null) errors.add('$n行目：科目コード「$e」は登録されていません');
      }
      rows.add(Student(c[0], c[1], c[2], int.tryParse(c[3]) ?? 0, enr));
    }
    final add = <Student>[], del = <Student>[];
    final chg = <List<Student>>[];
    if (errors.isEmpty) {
      final cur = roster;
      for (final r in rows) {
        final o = cur.where((s) => s.id == r.id).firstOrNull;
        if (o == null) {
          add.add(r);
          continue;
        }
        final oe = o.enr ?? courses.where((c) => isEnrolled(o, c)).map((c) => c.id).toList();
        if (o.name != r.name || o.fac != r.fac || o.year != r.year || oe.join() != r.enr!.join()) chg.add([Student(o.id, o.name, o.fac, o.year, oe), r]);
      }
      for (final o in cur.where((s) => s.enr != null)) {
        if (!rows.any((r) => r.id == o.id)) del.add(o);
      }
    }
    return CsvCheck(errors, rows, add, chg, del);
  }

  void applyCsv(Staff m, CsvCheck r) {
    final keep = roster.where((s) => s.enr == null && !r.rows.any((x) => x.id == s.id));
    final before = roster.length;
    put('meta', 'roster', {'list': [...r.rows, ...keep].map((s) => s.toJson()).toList(), 'at': now()});
    audit(m.name, '学務CSV取り込み', '学生・履修', '$before人', '追加${r.add.length}・変更${r.chg.length}・削除${r.del.length}');
    for (final c in r.chg) {
      audit(m.name, '学生データ変更', c[1].id, '${c[0].fac}${c[0].year}年 ${c[0].enr!.join(';')}', '${c[1].fac}${c[1].year}年 ${c[1].enr!.join(';')}');
    }
  }

  void changeRole(Staff m, String email, String role) {
    final s = staffBy(email)!;
    if (s.role == role) return;
    put('staff', email, {...asDoc(d['staff']![email]), 'role': role});
    audit(m.name, '権限変更', email, s.role, role);
  }

  void unlock(Staff m, String email) {
    del('lock', lockKey(email));
    audit(m.name, 'ロック解除', email, 'ロック中', '解除');
  }

  // ---------- シナリオ操作パネル ----------
  int lmsAssign(String courseId, String title, int hours) {
    final c = courseById(courseId)!;
    final lmsAt = now(), imp = lmsAt + (2 + fnv(title) % 9) * minMs;
    final id = uid('A');
    put('notices', id, {'id': id, 'type': 'assign', 'courseId': courseId, 'title': '${c.name} $title', 'body': '${c.lms}で新しい課題が登録されました。', 'src': c.lms, 'due': lmsAt + hours * hourMs, 'lmsAt': lmsAt, 'importedAt': imp, 'target': {'course': courseId}, 'createdAt': imp, 'by': 'LMS連携'});
    final mins = (imp - lmsAt) ~/ minMs;
    audit('LMS連携', '課題の取り込み', '${c.name} $title', '', '登録から$mins分で取り込み');
    return mins;
  }

  String lmsSubmit(String aid, String sid) {
    final a = notice(aid);
    if (a == null) return '課題が見つかりません';
    if (!targets(asDoc(a['target'])).any((s) => s.id == sid)) return 'この学生は対象科目を履修していません';
    put('subs', '${aid}__$sid', {'at': now()});
    return '提出を記録しました';
  }

  int simulateReads(String nid, double p) {
    final n = notice(nid);
    if (n == null) return 0;
    var k = 0;
    for (final sid in recips(n)) {
      if (testStudents.any((t) => t.id == sid) || isRead(n, sid)) continue;
      if (fnv('$sid$nid$p') % 100 < p * 100) {
        put('reads', '${nid}__$sid', {'at': now(), 'sid': sid, 'nid': nid});
        k++;
      }
    }
    return k;
  }

  void reviseTerms(String note) {
    final m = sim ?? {'base': baseTime, 'adv': 0, 'resetAt': loadAt, 'scenario': '標準'};
    put('meta', 'sim', {...m, 'terms': termsVer + 1, 'termsNote': note});
    audit('クレオ', '利用規約の改訂', '利用規約', '第$termsVer版', '第${termsVer + 1}版');
  }

  Future<void> reset(Scenario sc) async {
    final keep = ['fb'];
    for (final c in cols) {
      if (!keep.contains(c)) d[c] = <String, Doc>{};
    }
    await backend.clearExcept(keep);
    put('meta', 'sim', {'base': baseTime, 'adv': sc.adv, 'resetAt': DateTime.now().millisecondsSinceEpoch, 'scenario': sc.name, 'terms': sc.terms, 'termsNote': sc.terms > 1 ? '窓口予約の情報を相談対応に利用する旨を追加しました。' : ''});
  }

  // ---------- 出席 ----------
  String attCode(String cid, String dk) => '${1000 + fnv('$cid:$dk:att') % 9000}';
  bool attended(String cid, String dk, String sid) => d['att']!.containsKey('${cid}__${dk}__$sid');
  bool recordAttendance(String cid, String code, String sid) {
    final dk = dateKey(now());
    if (code.trim() != attCode(cid, dk)) return false;
    put('att', '${cid}__${dk}__$sid', {'at': now()});
    return true;
  }

  ({int a, int n}) attStat(Student s, Course c) {
    final base = s.id == 'S26E2002' ? 4 : (fnv(s.id) % 17 == 0 ? 5 : 9);
    final isTest = testStudents.any((t) => t.id == s.id);
    var a = 0, n = 0;
    for (var k = 0; k < 4; k++) {
      n++;
      if (fnv('${s.id}${c.id}$k') % 10 < base) a++;
    }
    final ws = weekStart();
    for (var dd = 0; dd < 5; dd++) {
      final day = ws + dd * dayMs;
      if (c.day != dd || day + 9 * hourMs > now()) continue;
      n++;
      final dk = dateKey(day);
      if (isTest ? attended(c.id, dk, s.id) : fnv('${s.id}${c.id}w$dk') % 10 < base) a++;
    }
    return (a: a, n: n);
  }

  double attRate(Student s) {
    var a = 0, n = 0;
    for (final c in courses) {
      if (!isEnrolled(s, c)) continue;
      final r = attStat(s, c);
      a += r.a;
      n += r.n;
    }
    return n == 0 ? 1 : a / n;
  }

  // ---------- 図書館 ----------
  List<({Book book, int due, bool renewed})> loans(String sid) {
    final out = <({Book book, int due, bool renewed})>[];
    for (final l in loan0[sid] ?? const <List<Object>>[]) {
      final b = catalog.firstWhere((x) => x.id == l[0]);
      final o = asDoc(d['lib']!['${sid}__${b.id}']);
      if (o['returned'] == true) continue;
      out.add((book: b, due: o['due'] != null ? asInt(o['due']) : baseTime + (l[1] as int) * dayMs, renewed: o['renewed'] == true));
    }
    return out;
  }

  bool onLoan(String bid) => loan0.entries.any((e) => e.value.any((l) => l[0] == bid) && asDoc(d['lib']!['${e.key}__$bid'])['returned'] != true);
  bool reserved(String sid, String bid) => d['lib']!.containsKey('R__${sid}__$bid');
  void renew(String sid, String bid) {
    final l = loans(sid).firstWhere((x) => x.book.id == bid);
    put('lib', '${sid}__$bid', {...asDoc(d['lib']!['${sid}__$bid']), 'due': l.due + 14 * dayMs, 'renewed': true});
  }

  void reserveBook(String sid, String bid) => put('lib', 'R__${sid}__$bid', {'at': now()});

  // ---------- 証明書 ----------
  List<MapEntry<String, Doc>> myCerts(String sid) => d['cert']!.entries.where((e) => e.value['sid'] == sid).toList()..sort((a, b) => asInt(b.value['at']).compareTo(asInt(a.value['at'])));
  String requestCert(String sid, String kind, int n, String method, String pay) {
    final fee = asInt(certKinds.firstWhere((k) => k[0] == kind)[1]) * n;
    final id = uid('C');
    final code = '${100000 + fnv(id) % 900000}';
    final mail = method.contains('郵送');
    put('cert', id, {'sid': sid, 'kind': kind, 'n': n, 'fee': fee, 'method': method, 'pay': pay, 'code': code, 'at': now(), 'status': mail ? '発送準備中' : '発行待ち'});
    put('notices', 'CE_$id', {
      'id': 'CE_$id',
      'type': 'notice',
      'title': '証明書の申請を受け付けました（$kind）',
      'body': mail ? '$kind×$n通を3〜5日で郵送します。' : '$methodで、引換番号 $code を入力して受け取ってください。',
      'important': false,
      'recipients': [sid],
      'createdAt': now(),
      'by': '教務課',
    });
    audit(sid, '証明書の申請', kind, '', '$n通・$fee円・$pay');
    return id;
  }

  void finishCert(String id) {
    final c = d['cert']![id]!;
    put('cert', id, {...c, 'status': '${c['method']}'.contains('郵送') ? '発送済み' : '受取済み', 'doneAt': now()});
  }

  // ---------- クーポン ----------
  List<Doc> coupons(Student s) {
    final all = [...coupons0(), ...d['cpdef']!.values];
    return all.where((c) {
      final ys = asList(c['years']);
      return ys.isEmpty || ys.contains(s.year);
    }).toList()
      ..sort((a, b) => asInt(a['until']).compareTo(asInt(b['until'])));
  }

  Doc? couponUsed(String sid, String cid) => d['cpn']!['${sid}__$cid'];
  void useCoupon(String sid, String cid) => put('cpn', '${sid}__$cid', {'at': now()});
  int sendCoupon(String title, String shop, int days, String year) {
    final id = uid('CP');
    final c = {'id': id, 'title': title, 'shop': shop, 'until': now() + days * dayMs, 'note': '', 'years': year.isEmpty ? <int>[] : [int.parse(year)]};
    put('cpdef', id, c);
    final tg = targets({'year': year});
    put('notices', 'CPN_$id', {'id': 'CPN_$id', 'type': 'coupon', 'cpId': id, 'title': '【クーポン】$shop：$title', 'body': '${fmtMd(asInt(c['until']))}まで使えます。', 'important': false, 'recipients': tg.map((s) => s.id).toList(), 'createdAt': now(), 'by': 'APPBOX クーポン'});
    return tg.length;
  }

  // ---------- アンケート ----------
  int createSurvey(Staff m, String title, String q, List<String> opts, int days, String fac, String year) {
    final tg = targets({'fac': fac, 'year': year});
    if (tg.isEmpty) return 0;
    final id = uid('V'), nid = 'SV_$id';
    put('svy', id, {'id': id, 'title': title, 'q': q, 'opts': opts, 'until': now() + days * dayMs, 'createdAt': now(), 'nid': nid, 'by': m.name});
    put('notices', nid, {'id': nid, 'type': 'survey', 'svyId': id, 'title': '【アンケート】$title', 'body': '${fmtMd(now() + days * dayMs)}までにご回答ください。', 'important': false, 'target': {'fac': fac, 'year': year}, 'recipients': tg.map((s) => s.id).toList(), 'createdAt': now(), 'by': m.dept, 'byEmail': m.email});
    audit(m.name, 'アンケート配信', title, '', '${tg.length}人');
    return tg.length;
  }

  Doc? answer(String vid, String sid) => d['ans']!['${vid}__$sid'];
  void answerSurvey(String vid, String sid, int opt) => put('ans', '${vid}__$sid', {'vid': vid, 'opt': opt, 'at': now()});
  int simulateSurveyAnswers() {
    var k = 0;
    for (final v in d['svy']!.values) {
      final n = d['notices']![v['nid']];
      if (n == null) continue;
      final opts = asList(v['opts']);
      for (final sid in recips(n)) {
        if (testStudents.any((t) => t.id == sid) || answer('${v['id']}', sid) != null) continue;
        if (fnv('$sid${v['id']}') % 100 < 55) {
          answerSurvey('${v['id']}', sid, fnv('$sid${v['id']}o') % opts.length);
          k++;
        }
      }
    }
    return k;
  }

  // ---------- つまずきの早期把握 ----------
  ({int score, List<String> reasons}) riskOf(Student s) {
    final r = <String>[];
    var sc = 0;
    final ar = attRate(s);
    if (ar < .8) {
      sc += ((1 - ar) * 70).round();
      r.add('出席率 ${(ar * 100).round()}%');
    }
    final ui = notices.where((n) => n['important'] == true && asInt(n['createdAt']) <= now() && now() - asInt(n['createdAt']) > 2 * dayMs && recips(n).contains(s.id) && !isRead(n, s.id)).length;
    if (ui > 0) {
      sc += ui * 10;
      r.add('重要連絡の未読 $ui件（2日以上）');
    }
    final ua = notices.where((n) => n['type'] == 'assign' && asInt(n['due']) < now() && targets(asDoc(n['target'])).any((x) => x.id == s.id) && !submitted(n, s.id)).length;
    if (ua > 0) {
      sc += ua * 15;
      r.add('課題の未提出 $ua件');
    }
    if (d['consults']!.values.any((c) => c['sid'] == s.id && ['学費', '奨学金'].contains(c['theme']))) {
      sc += 15;
      r.add('学費・奨学金の相談あり');
    }
    if (loans(s.id).any((l) => l.due < now() - 7 * dayMs)) {
      sc += 5;
      r.add('図書の長期延滞');
    }
    final mv = moodOf(s.id);
    if (mv != null && mv >= 3) {
      sc += mv == 4 ? 25 : 15;
      r.add('気持ちチェック「${moods[mv]}」');
    }
    return (score: sc, reasons: r);
  }

  void sendInterview(Staff m, Student s) {
    final nid = uid('N');
    put('notices', nid, {
      'id': nid,
      'type': 'notice',
      'title': '学生課からのお知らせ（面談のご案内）',
      'body': '${s.name}さん、最近の学生生活で困っていることはありませんか。学生課で個別にお話を聞く時間を設けています。AI相談の「窓口の来訪予約」から都合のよい時間を選んでください。',
      'important': true,
      'personal': true,
      'recipients': [s.id],
      'createdAt': now(),
      'by': m.dept,
      'byEmail': m.email,
    });
    put('riskc', s.id, {'at': now(), 'by': m.name});
    audit(m.name, '面談の案内', s.id, '', '送信');
  }

  // ---------- 差別化：届くまで追いかける ----------
  /// 職員が配信した連絡（と初期データ）。図書館・出席などの自動通知や個別の案内は含めない
  bool staffSent(Doc n) => ['notice', 'cancel', 'room'].contains(n['type']) && (n['id'] == 'N0' || n['id'] == 'N1' || (n['byEmail'] != null && n['personal'] != true));
  Map<String, bool> get escCfg {
    final m = asDoc(d['meta']!['esc']);
    return {for (final k in ['on24', 'on48', 'on72']) k: m[k] != false};
  }

  void toggleEsc(Staff m, String k) {
    final c = escCfg;
    put('meta', 'esc', {...c, k: !c[k]!});
    audit(m.name, '自動エスカレーション設定', k, c[k]! ? '有効' : '無効', c[k]! ? '無効' : '有効');
  }

  void escalate() {
    final t = now(), cfg = escCfg;
    for (final n in notices) {
      if (n['important'] != true || asInt(n['createdAt']) > t || !staffSent(n)) continue;
      final age = t - asInt(n['createdAt']);
      final un = recips(n).where((s) => !isRead(n, s)).toList();
      if (un.isEmpty) continue;
      final base = d['notices']![n['id']] ?? n;
      if (cfg['on24']! && age >= 24 * hourMs && base['esc24'] == null) {
        put('notices', '${n['id']}', {...base, 'esc24': t, 'renotify': [...asList(base['renotify']), {'at': t, 'sids': un, 'auto': true}]});
        audit('自動配信', '未読者へ自動再通知（24時間）', '${n['title']}', '', '${un.length}人');
        continue;
      }
      if (cfg['on48']! && age >= 48 * hourMs && base['esc48'] == null) {
        var k = 0;
        for (final sid in un) {
          final sh = asDoc(acct(sid)['share']);
          if (sh['notice'] == true) {
            put('gnote', '${n['id']}__$sid', {'sid': sid, 'at': t, 'text': '「${n['title']}」をご本人がまだ確認していません。ご家庭でもお声がけをお願いします。'});
            k++;
          }
        }
        put('notices', '${n['id']}', {...base, 'esc48': t, 'esc48n': k});
        audit('自動配信', '保護者へ通知（48時間・共有に同意した人のみ）', '${n['title']}', '', '$k人');
        continue;
      }
      if (cfg['on72']! && age >= 72 * hourMs && base['esc72'] == null) {
        put('notices', '${n['id']}', {...base, 'esc72': t});
        mail('${base['byEmail'] ?? 'kyomu@sakura.example'}', '【未読者リスト】${n['title']}（${un.length}人）');
        audit('自動配信', '担当職員へ未読者リストを送付（72時間）', '${n['title']}', '', '${un.length}人');
      }
    }
  }

  /// 既読されやすい時刻（昼休み12:10・夕方18:30）のうち、次に来るもの
  int bestTime() {
    final t = now();
    final d0 = parseDateKey(dateKey(t));
    return [d0 + 12 * hourMs + 10 * minMs, d0 + 18 * hourMs + 30 * minMs, d0 + dayMs + 12 * hourMs + 10 * minMs].firstWhere((x) => x > t + 10 * minMs);
  }

  // ---------- 差別化：気持ちチェックイン ----------
  String weekKey() => dateKey(weekStart());
  int? myMood(String sid) {
    final m = d['mood']!['${sid}__${weekKey()}'];
    return m == null ? null : asInt(m['v']);
  }

  void setMood(String sid, int v) => put('mood', '${sid}__${weekKey()}', {'v': v, 'at': now()});
  int? moodOf(String sid) {
    final m = myMood(sid);
    if (m != null) return m;
    if (testStudents.any((t) => t.id == sid)) return null;
    final r = fnv('$sid${weekKey()}m') % 100;
    return r < 6 ? 4 : (r < 14 ? 3 : null);
  }

  String moodHelp(String sid) {
    final id = uid('Q');
    final ticket = 'U-${1000 + fnv(id) % 9000}';
    put('consults', id, {
      'sid': sid,
      'createdAt': now(),
      'status': 'handoff',
      'dept': '学生課',
      'ticket': ticket,
      'theme': '学生生活',
      'handoffAt': now(),
      'msgs': [
        {'role': 'sys', 'text': '気持ちチェックから学生相談室（学生課）に相談を受け付けました（受付番号 $ticket）', 'at': now()}
      ],
    });
    return id;
  }

  // ---------- 差別化：ビーコン自動出席 ----------
  String beaconEnter(String sid, String cid) {
    final s = stu(sid), c = courseById(cid);
    if (s == null || c == null) return '今日は授業がありません';
    if (!isEnrolled(s, c)) return 'この学生はこの授業を履修していません';
    final dk = dateKey(now());
    if (attended(cid, dk, sid)) return 'すでに出席済みです';
    put('att', '${cid}__${dk}__$sid', {'at': now(), 'by': 'beacon'});
    final nid = 'BC_${cid}_${dk}_$sid';
    put('notices', nid, {'id': nid, 'type': 'notice', 'title': '出席を登録しました（${c.name}）', 'body': '教室（${c.room}）のビーコンを検知したため、自動で出席を登録しました。', 'important': false, 'recipients': [sid], 'createdAt': now(), 'by': '出席（自動）'});
    return '${s.name}さんが教室に入り、自動で出席が付きました';
  }

  // ---------- 差別化：保護者との情報共有・校友モード ----------
  void toggleShare(String sid, String k) {
    final a = acct(sid);
    final cur = {'att': false, 'notice': false, 'fee': false, ...asDoc(a['share']).map((kk, v) => MapEntry(kk, v == true))};
    final nx = {...cur, k: !cur[k]!};
    put('acct', sid, {...a, 'share': nx.values.any((v) => v) ? nx : null, 'shareAt': now()});
    audit(sid, '保護者との情報共有', k, cur[k]! ? '共有' : '非共有', nx[k]! ? '共有' : '非共有');
  }

  bool isAlumni(String sid) => acct(sid)['alumni'] == true;
  void toggleAlumni(String sid) => put('acct', sid, {...acct(sid), 'alumni': !isAlumni(sid)});
  bool joined(String sid, String eid) => d['evt']!.containsKey('${sid}__$eid');
  void joinEvent(String sid, String eid) => put('evt', '${sid}__$eid', {'at': now()});

  // ---------- 利用者の声：授業前の通知・個人の予定・メモ ----------
  int classStart(int t, Course c) {
    final hm = periodTimes[c.period - 1].split(':');
    return parseDateKey(dateKey(t)) + int.parse(hm[0]) * hourMs + int.parse(hm[1]) * minMs;
  }

  void classReminder(int t) {
    final sid = currentStudent;
    if (sid == null || !alive(sid) || acct(sid)['remind'] == false) return;
    final s = stu(sid);
    if (s == null) return;
    final d = jst(t).weekday - 1, dk = dateKey(t);
    for (final c in courses.where((c) => c.day == d && isEnrolled(s, c))) {
      final st0 = classStart(t, c);
      final id = 'RM_${c.id}_${dk}_$sid';
      final x = slotState(c, d);
      if (t >= st0 - 10 * minMs && t < st0 && !d0Has(id) && !x.cancelled) {
        put('notices', id, {'id': id, 'type': 'notice', 'title': 'まもなく${c.period}限「${c.name}」', 'body': '${periodTimes[c.period - 1]}から ${x.room} で始まります。', 'important': false, 'recipients': [sid], 'createdAt': t, 'by': '授業リマインド'});
      }
    }
  }

  bool d0Has(String id) => d['notices']!.containsKey(id);
  List<MapEntry<String, Doc>> personalEvents(String sid) {
    final l = d['pev']!.entries.where((e) => e.value['sid'] == sid).toList();
    l.sort((a, b) => asInt(a.value['d']) != asInt(b.value['d']) ? asInt(a.value['d']) - asInt(b.value['d']) : '${a.value['from']}'.compareTo('${b.value['from']}'));
    return l;
  }

  void addEvent(String sid, String title, int day, String from, String to, int color) => put('pev', uid('P'), {'sid': sid, 'title': title, 'd': day, 'from': from, 'to': to, 'col': color});
  String memoOf(String sid, String cid) => '${d['memo']!['${sid}__$cid']?['t'] ?? ''}';
  void saveMemo(String sid, String cid, String t) => put('memo', '${sid}__$cid', {'t': t, 'at': now()});
  int unreadForCourse(String sid, String cid) => myNotices(sid).where((n) => (n['courseId'] == cid || asDoc(n['target'])['course'] == cid) && !isRead(n, sid)).length;

  // ---------- 利用者の声：キャンパス情報 ----------
  List<int> busTimes() {
    final t = now(), d0 = parseDateKey(dateKey(t));
    final out = <int>[];
    for (var m = 7 * 60 + 40; m <= 21 * 60 && out.length < 3; m += 20) {
      final x = d0 + m * minMs;
      if (x >= t) out.add(x);
    }
    return out;
  }

  ({double lib, double caf, double pc}) crowd() {
    final j = jst(now());
    final h = j.hour + j.minute / 60;
    final lib = h < 9 ? .1 : (h < 12 ? .55 : (h < 13 ? .35 : (h < 18 ? .78 : (h < 21 ? .5 : 0.0))));
    final caf = (h >= 11.75 && h < 13.25) ? .92 : ((h >= 11 && h < 14) ? .55 : ((h >= 8 && h < 20) ? .2 : 0.0));
    final pc = h < 9 ? .05 : (h < 18 ? .66 : (h < 21 ? .3 : 0.0));
    return (lib: lib, caf: caf, pc: pc);
  }

  // ---------- 利用者の声：アプリの状態（オフライン・ロック） ----------
  void setOffline(bool v) {
    offline = v;
    offlineAt = v ? now() : null;
    notifyListeners();
  }

  void relaunch() {
    final sid = currentStudent;
    locked = sid != null && acct(sid)['bio'] == true;
    notifyListeners();
  }

  void bioUnlock() {
    locked = false;
    notifyListeners();
  }

  // ================= 教職員向けアプリ =================
  Staff asStaff(AppStaff m) => Staff(m.id, m.name, m.role, m.dept, true, m.courses);
  List<Student> enrolledOf(Course c) => roster.where((s) => alive(s.id) && isEnrolled(s, c)).toList();
  int startOn(Course c, int day) {
    final hm = periodTimes[c.period - 1].split(':');
    return parseDateKey(dateKey(day)) + int.parse(hm[0]) * hourMs + int.parse(hm[1]) * minMs;
  }

  List<int> classDates(Course c, int n) {
    final out = <int>[];
    final t0 = parseDateKey(dateKey(now()));
    for (var i = 0; out.length < n && i < 30; i++) {
      final d = t0 + i * dayMs;
      if (jst(d).weekday - 1 == c.day) out.add(d);
    }
    return out;
  }

  /// 授業中の出席（テスト用の学生は実際の操作だけ、それ以外は開始前後で徐々に増える）
  bool liveAtt(Student s, Course c, String dk) {
    if (attended(c.id, dk, s.id)) return true;
    if (testStudents.any((t) => t.id == s.id)) return false;
    final st0 = startOn(c, parseDateKey(dk));
    final f = ((now() - (st0 - 5 * minMs)) / (20 * minMs)).clamp(0.0, 1.0);
    return fnv('${s.id}${dk}sa') % 100 < f * 88;
  }

  // 面談（オフィスアワー）
  Map<String, Doc> get _oh0 {
    final a = enrolledOf(courseById('C102')!).where((s) => !testStudents.any((t) => t.id == s.id)).toList();
    final b = enrolledOf(courseById('C103')!).where((s) => !testStudents.any((t) => t.id == s.id)).toList();
    return {
      if (a.isNotEmpty) 'OH1': {'sid': a.first.id, 'tid': 'kyoin@sakura.example', 'cid': 'C102', 'at': baseTime + dayMs + 3 * hourMs + 10 * minMs, 'text': 'レポートのテーマの決め方について相談したいです。', 'status': 'req', 'createdAt': baseTime - 5 * hourMs},
      if (b.isNotEmpty) 'OH2': {'sid': b.first.id, 'tid': 'kyoin@sakura.example', 'cid': 'C103', 'at': baseTime + dayMs + 3 * hourMs + 30 * minMs, 'text': '前回欠席した回の資料をいただきたいです。', 'status': 'ok', 'createdAt': baseTime - 28 * hourMs},
    };
  }

  List<MapEntry<String, Doc>> ohList() {
    final m = {..._oh0, ...d['oh']!};
    return m.entries.toList()..sort((x, y) => asInt(x.value['at']).compareTo(asInt(y.value['at'])));
  }

  List<int> ohSlots() {
    final out = <int>[];
    final t0 = parseDateKey(dateKey(now()));
    for (var i = 1; out.length < 6 && i < 21; i++) {
      final d = t0 + i * dayMs;
      if (jst(d).weekday == 3) {
        for (final mm in [12 * 60 + 10, 12 * 60 + 30]) {
          out.add(d + mm * minMs);
        }
      }
    }
    return out;
  }

  void ohRequest(String sid, String cid, int at, String text) {
    final tch = appStaff.firstWhere((x) => x.courses.contains(cid));
    put('oh', uid('OH'), {'sid': sid, 'tid': tch.id, 'cid': cid, 'at': at, 'text': text, 'status': 'req', 'createdAt': now()});
    final id = uid('N');
    put('notices', id, {'id': id, 'type': 'notice', 'staff': true, 'title': '面談の申し込みがあります（${stu(sid)?.name ?? sid}さん）', 'body': '${fmtDt(at)}／$text', 'important': false, 'recipients': [tch.id], 'createdAt': now(), 'by': '学生アプリ'});
  }

  void ohDecide(AppStaff m, String id, bool ok) {
    final o = ohList().firstWhere((e) => e.key == id).value;
    put('oh', id, {...o, 'status': ok ? 'ok' : 'ng'});
    final nid = uid('N');
    put('notices', nid, {
      'id': nid, 'type': 'notice', 'personal': true,
      'title': ok ? '面談が確定しました（${m.name} ${m.title}）' : '面談の日時を調整させてください（${m.name} ${m.title}）',
      'body': ok ? '${fmtDt(asInt(o['at']))}から20分、${m.room}でお待ちしています。' : '申し込みいただいた${fmtDt(asInt(o['at']))}は都合がつきません。別の日時で申し込んでください。',
      'important': false, 'recipients': [o['sid']], 'createdAt': now(), 'by': m.name,
    });
  }

  String simulateOhRequest() {
    final id = uid('OH');
    final g = enrolledOf(courseById('C102')!).where((s) => !testStudents.any((t) => t.id == s.id)).toList();
    final s = g[fnv(id) % g.length];
    put('oh', id, {'sid': s.id, 'tid': 'kyoin@sakura.example', 'cid': 'C102', 'at': ohSlots()[fnv(id) % 4], 'text': '期末レポートの評価方法について質問があります。', 'status': 'req', 'createdAt': now()});
    return s.name;
  }

  // 教員：休講・教室変更・履修者への連絡・リマインド・学生課への共有
  int teacherChange(AppStaff m, Course c, String type, String dk, String? room, String note) {
    final day = '${int.parse(dk.substring(5, 7))}月${int.parse(dk.substring(8, 10))}日', per = '${c.period}限';
    final title = type == 'cancel' ? '【休講】${c.name}（$day$per）' : '【教室変更】${c.name}（$day$per）';
    final body = (type == 'cancel' ? '$day$perの「${c.name}」は休講とします。' : '$day$perの「${c.name}」の教室を、${c.room}から$roomに変更します。') + (note.isNotEmpty ? '$note。' : (type == 'cancel' ? '補講日は決まり次第お知らせします。' : 'お間違えのないようご注意ください。'));
    final r = enrolledOf(c).map((s) => s.id).toList();
    final id = uid('N');
    put('notices', id, {'id': id, 'type': type, 'title': title, 'body': body, 'important': true, 'target': {'course': c.id}, 'courseId': c.id, 'date': dk, 'room': room, 'recipients': r, 'createdAt': now(), 'pushedAt': now() + 1500, 'by': m.name, 'byEmail': m.id});
    audit(m.name, type == 'cancel' ? '休講の連絡（アプリ）' : '教室変更の連絡（アプリ）', title, '', '${r.length}人');
    return r.length;
  }

  int teacherMessage(AppStaff m, Course c, String title, String body, bool important) {
    final r = enrolledOf(c).map((s) => s.id).toList();
    final id = uid('N');
    put('notices', id, {'id': id, 'type': 'notice', 'title': title, 'body': body, 'important': important, 'target': {'course': c.id}, 'courseId': c.id, 'recipients': r, 'createdAt': now(), 'pushedAt': now() + 1500, 'by': m.name, 'byEmail': m.id});
    audit(m.name, '履修者への連絡（アプリ）', title, '', '${r.length}人');
    return r.length;
  }

  int teacherRemind(AppStaff m, Doc a) {
    final un = targets(asDoc(a['target'])).where((s) => !submitted(a, s.id)).map((s) => s.id).toList();
    final id = uid('N');
    put('notices', id, {'id': id, 'type': 'notice', 'personal': true, 'title': '【提出のお願い】${a['title']}', 'body': '締切は${fmtDt(asInt(a['due']))}です。まだ提出が確認できていません。${a['src'] ?? 'LMS'}から提出してください。（担当：${m.name}）', 'important': false, 'courseId': a['courseId'], 'recipients': un, 'createdAt': now(), 'by': m.name, 'byEmail': m.id});
    audit(m.name, '課題のリマインド', '${a['title']}', '', '${un.length}人');
    return un.length;
  }

  bool sharedBy(String sid, String from) => d['snote']!.values.any((n) => n['sid'] == sid && n['from'] == from);
  void shareToAffairs(AppStaff m, Student s, Course c) {
    final r = attStat(s, c);
    put('snote', uid('SN'), {'sid': s.id, 'kind': 'share', 'from': m.id, 'byName': '${m.name} ${m.title}', 'text': '「${c.name}」の出席が ${r.a}/${r.n}回（${(r.a * 100 / r.n).round()}%）です。様子を見ていただけますか。', 'at': now()});
  }

  // 学生課：相談・窓口予約・見守り・記録
  List<MapEntry<String, Doc>> consFor(String dept, {bool waiting = false}) => inbox(Staff('', '', '', dept, true), openOnly: waiting);
  List<(int, Doc)> todayResv(String dept) {
    final dk = dateKey(now());
    final l = <(int, Doc)>[];
    for (final e in d['resv']!.entries) {
      if (!e.key.startsWith('${dept}_')) continue;
      final t = int.tryParse(e.key.split('_').last) ?? 0;
      if (dateKey(t) == dk) l.add((t, e.value));
    }
    l.sort((a, b) => a.$1.compareTo(b.$1));
    return l;
  }

  int _wlKey = -1;
  List<({Student s, int score, List<String> reasons})> _wl = [];
  List<({Student s, int score, List<String> reasons})> watchList() {
    final k = now() ~/ (5 * minMs) + d['consults']!.length * 7 + d['mood']!.length * 13;
    if (k != _wlKey) {
      _wlKey = k;
      _wl = roster.where((s) => alive(s.id)).map((s) {
        final r = riskOf(s);
        return (s: s, score: r.score, reasons: r.reasons);
      }).where((x) => x.score >= 20).toList()
        ..sort((a, b) => b.score - a.score);
    }
    return _wl;
  }

  List<MapEntry<String, Doc>> notesFor(String sid) => d['snote']!.entries.where((e) => e.value['sid'] == sid).toList()..sort((a, b) => asInt(b.value['at']).compareTo(asInt(a.value['at'])));
  List<MapEntry<String, Doc>> unseenShares() => d['snote']!.entries.where((e) => e.value['kind'] == 'share' && e.value['seen'] != true).toList();
  void markSharesSeen(String sid) {
    for (final e in notesFor(sid)) {
      if (e.value['kind'] == 'share' && e.value['seen'] != true) put('snote', e.key, {...e.value, 'seen': true});
    }
  }

  void addNote(AppStaff m, String sid, String text) => put('snote', uid('SN'), {'sid': sid, 'kind': 'note', 'from': m.id, 'byName': m.name, 'text': text, 'at': now()});

  // 職員：出退勤
  Doc kintai(String id) => asDoc(d['kintai']!['${id}__${dateKey(now())}']);
  void punch(String id, String k) => put('kintai', '${id}__${dateKey(now())}', {...kintai(id), k: now()});

  // 教職員：施設予約
  String roomKey(String room, int day, int h) => '${room}_${dateKey(day)}_$h';
  bool roomBusy(String k) => d['frsv']![k] == null && fnv(k) % 4 == 0;
  Doc? roomBooking(String k) => d['frsv']![k];
  void bookRoom(String k, String by, String purpose) => put('frsv', k, {'by': by, 'purpose': purpose, 'at': now()});
  void cancelRoom(String k) => del('frsv', k);
  List<int> roomDays() {
    final out = <int>[];
    final t0 = parseDateKey(dateKey(now()));
    for (var i = 0; out.length < 5 && i < 10; i++) {
      final d = t0 + i * dayMs;
      if (jst(d).weekday <= 5) out.add(d);
    }
    return out;
  }

  // 教職員共通：安否確認
  Doc? get safetyNow {
    final s = d['meta']!['safety'];
    return s == null || s['closed'] == true ? null : s;
  }

  Doc? get safetyLast => d['meta']!['safety'];
  void startSafety(String title) {
    final id = uid('SF');
    put('meta', 'safety', {'id': id, 'at': now(), 'title': title});
    put('notices', 'SF_$id', {'id': 'SF_$id', 'type': 'safety', 'title': '【安否確認】$title', 'body': 'アプリのホーム画面から、あなたの状況と出勤できるかを回答してください。', 'important': false, 'recipients': [for (final a in appStaff) a.id], 'createdAt': now(), 'by': '総務課（防災）'});
  }

  void endSafety() {
    final s = d['meta']!['safety'];
    if (s != null) put('meta', 'safety', {...s, 'closed': true});
  }

  Doc? safetyAnswer(String id) {
    final s = safetyLast;
    return s == null ? null : d['safety']!['${s['id']}__$id'];
  }

  List<Doc> safetyAnswers() {
    final s = safetyLast;
    if (s == null) return [];
    return d['safety']!.entries.where((e) => e.key.startsWith('${s['id']}__')).map((e) => e.value).toList();
  }

  void answerSafety(AppStaff m, String state, String go) {
    final s = safetyNow;
    if (s == null) return;
    put('safety', '${s['id']}__${m.id}', {'st': state, 'go': go, 'at': now(), 'name': m.name});
  }

  // 業務AI（規程に根拠がなければ推測で答えない）
  ({String text, String? ref}) staffAnswer(String q, String name) {
    final n = q.replaceAll(RegExp(r'[？?。、！!\s]'), '');
    if (RegExp('ありがと|助か').hasMatch(n)) return (text: 'どういたしまして。ほかにも手続きで分からないことがあれば聞いてください。', ref: null);
    if (RegExp('^(こんにち|おは|こんば)').hasMatch(n)) return (text: 'こんにちは、$nameさん。休暇・出張・購入・在宅勤務などの手続きをご案内します。', ref: null);
    List<String>? best;
    var bs = 0;
    for (final k in staffKb) {
      var sc = 0;
      for (final w in k[3].split(' ')) {
        if (n.contains(w)) sc += w.length;
      }
      if (sc > bs) {
        bs = sc;
        best = k;
      }
    }
    if (best == null) return (text: '学内の規程に根拠が見つからないため、推測ではお答えしません。総務課（内線2100）にお問い合わせください。', ref: null);
    return (text: best[1], ref: best[2]);
  }

  // ================= 教員：研究・学会 =================
  bool presented(String tid, String cf) => asDoc(d['conf']!['${tid}__$cf'])['pres'] == true;
  void markPresented(String tid, String cf) => put('conf', '${tid}__$cf', {'pres': true, 'at': now()});
  List<MapEntry<String, Doc>> tripsOf(String tid) => d['trip']!.entries.where((e) => e.value['tid'] == tid).toList()..sort((a, b) => asInt(a.value['from']).compareTo(asInt(b.value['from'])));
  int tripCost(Doc t) {
    if ((t['status'] == 'paid' || t['status'] == 'settle') && t['settle'] != null) return asInt(asDoc(t['settle'])['total']);
    final c = asDoc(t['cost']);
    return asInt(c['tr']) + asInt(c['ht']) + asInt(c['fee']);
  }

  ({int used, int plan, int left}) fundUse(String tid, String f) {
    var used = fundHist0.where((h) => h.fund == f && h.t <= now()).fold(0, (a, h) => a + h.amt);
    var plan = 0;
    for (final e in tripsOf(tid)) {
      if (e.value['fund'] != f) continue;
      if (e.value['status'] == 'back') continue;
      if (e.value['status'] == 'paid') {
        used += tripCost(e.value);
      } else {
        plan += tripCost(e.value);
      }
    }
    return (used: used, plan: plan, left: funds[f]! - used - plan);
  }

  List<(Course, String)> conflictsOf(AppStaff m, Conf cf) {
    final out = <(Course, String)>[];
    for (final cid in m.courses) {
      final c = courseById(cid)!;
      for (var i = 0; i < cf.days; i++) {
        final day = cf.from + i * dayMs;
        if (jst(day).weekday - 1 == c.day) out.add((c, dateKey(day)));
      }
    }
    return out;
  }

  int _cancelFor(AppStaff m, Course c, String dk, String note) {
    final day = '${int.parse(dk.substring(5, 7))}月${int.parse(dk.substring(8, 10))}日', per = '${c.period}限';
    final r = enrolledOf(c).map((s) => s.id).toList();
    final id = uid('N');
    final title = '【休講】${c.name}（$day$per）';
    put('notices', id, {'id': id, 'type': 'cancel', 'title': title, 'body': '$day$perの「${c.name}」は休講とします。$note', 'important': true, 'target': {'course': c.id}, 'courseId': c.id, 'date': dk, 'recipients': r, 'createdAt': now(), 'pushedAt': now() + 1500, 'by': m.name, 'byEmail': m.id});
    audit(m.name, '休講の連絡（学会出張）', title, '', '${r.length}人');
    return r.length;
  }

  int applyTrip(AppStaff m, Conf cf, int tr, int ht, int fee, String fund, bool cancelClasses) {
    for (final e in tripsOf(m.id).where((e) => e.value['cf'] == cf.id && e.value['status'] == 'back').toList()) {
      del('trip', e.key);
    }
    final cx = <List<String>>[];
    if (cancelClasses) {
      for (final x in conflictsOf(m, cf)) {
        _cancelFor(m, x.$1, x.$2, '担当教員の学会出張のため。補講日は決まり次第お知らせします。');
        cx.add([x.$1.id, x.$2]);
      }
    }
    put('trip', uid('TR'), {'tid': m.id, 'cf': cf.id, 'from': cf.from, 'days': cf.days, 'cost': {'tr': tr, 'ht': ht, 'fee': fee}, 'fund': fund, 'status': 'req', 'at': now(), 'cancelled': cx});
    audit(m.name, '学会出張の申請', cf.name, '', yen(tr + ht + fee));
    return cx.length;
  }

  void settleTrip(String id, int tr, int ht, int fee) {
    final x = d['trip']![id]!;
    put('trip', id, {...x, 'status': 'settle', 'settle': {'tr': tr, 'ht': ht, 'fee': fee, 'total': tr + ht + fee}, 'settleAt': now()});
  }

  // 学生の公欠
  List<MapEntry<String, Doc>> kkAll() {
    final g = roster.where((s) => isEnrolled(s, courseById('C102')!) && !testStudents.any((t) => t.id == s.id) && s.year >= 2).toList();
    final seed = <String, Doc>{
      if (g.isNotEmpty) 'KK1': {'sid': g.first.id, 'cid': 'C102', 'dk': '2027-04-19', 'reason': '学会発表', 'detail': '日本統計学会 春季集会でのポスター発表（指導教員と共同）', 'att': '発表プログラム.pdf', 'status': 'req', 'tid': 'kyoin@sakura.example', 'at': baseTime - 3 * hourMs},
    };
    return {...seed, ...d['kk']!}.entries.toList()..sort((a, b) => asInt(b.value['at']).compareTo(asInt(a.value['at'])));
  }

  void kkRequest(String sid, String cid, String dk, String reason, String detail, String att) {
    final tch = appStaff.firstWhere((y) => y.courses.contains(cid));
    put('kk', uid('KK'), {'sid': sid, 'cid': cid, 'dk': dk, 'reason': reason, 'detail': detail, 'att': att, 'status': 'req', 'tid': tch.id, 'at': now()});
    final id = uid('N');
    put('notices', id, {'id': id, 'type': 'notice', 'staff': true, 'title': '公欠の申請があります（${stu(sid)?.name}さん）', 'body': '${courseById(cid)!.name} ${dk.substring(5).replaceAll('-', '/')}／$reason：$detail', 'important': false, 'recipients': [tch.id], 'createdAt': now(), 'by': '学生アプリ'});
  }

  void kkDecide(AppStaff m, String id, bool ok) {
    final k = kkAll().firstWhere((e) => e.key == id).value;
    final c = courseById('${k['cid']}')!;
    put('kk', id, {...k, 'status': ok ? 'ok' : 'ng', 'doneAt': now()});
    if (ok) put('att', '${k['cid']}__${k['dk']}__${k['sid']}', {'at': now(), 'kouketsu': true});
    final nid = uid('N');
    final day = '${k['dk']}'.substring(5).replaceAll('-', '/');
    put('notices', nid, {
      'id': nid, 'type': 'notice', 'personal': true,
      'title': ok ? '公欠が承認されました（${c.name}）' : '公欠の申請について（${c.name}）',
      'body': ok ? '$dayの「${c.name}」は公欠（出席扱い）になりました。${m.name}先生より：発表がんばってください。' : '今回の申請は公欠として認められませんでした。詳しくは${m.name}先生に確認してください。',
      'important': false, 'recipients': [k['sid']], 'createdAt': now(), 'by': m.name,
    });
  }

  /// 締切の通知・学部長の承認・旅費の振込（模擬時刻で進む）
  void researchTick(int t) {
    for (final a in appStaff.where((x) => x.role == '教員')) {
      for (final cf in conferences) {
        final id = 'CFD_${cf.id}_${a.id}';
        if (t >= cf.due - 3 * dayMs && t < cf.due && !presented(a.id, cf.id) && !d['notices']!.containsKey(id)) {
          put('notices', id, {'id': id, 'type': 'notice', 'staff': true, 'title': '【締切まで${dur(cf.due - t)}】${cf.name}の発表申込', 'body': '発表申込の締切は${fmtDt(cf.due)}です。アプリの「研究・学会」から状況を確認できます。', 'important': false, 'recipients': [a.id], 'createdAt': t, 'by': '学会スケジュール'});
        }
      }
    }
  }

  // 管理Web：学部長・経理の業務
  String _who(String tid) {
    final a = appStaffBy(tid);
    return a == null ? tid : '${a.name} ${a.title}';
  }

  void approveTrip(Staff m, String id) {
    final x = d['trip']![id]!, cf = confById('${x['cf']}');
    put('trip', id, {...x, 'status': 'ok', 'okAt': now(), 'okBy': m.name});
    put('notices', 'TRO_$id', {'id': 'TRO_$id', 'type': 'notice', 'staff': true, 'title': '学会出張が承認されました（${cf.name}）', 'body': '${m.name}が出張を承認しました。出張から戻ったら、アプリで領収書を撮影して旅費を精算してください。', 'important': false, 'recipients': [x['tid']], 'createdAt': now(), 'by': '${m.dept} ${m.role}'});
    audit(m.name, '学会出張の承認', '${_who('${x['tid']}')} ${cf.name}', '承認待ち', '承認済み');
  }

  void returnTrip(Staff m, String id, String note) {
    final x = d['trip']![id]!, cf = confById('${x['cf']}');
    put('trip', id, {...x, 'status': 'back', 'backNote': note, 'backAt': now(), 'backBy': m.name});
    final nid = uid('N');
    put('notices', nid, {'id': nid, 'type': 'notice', 'staff': true, 'title': '学会出張の申請が差し戻されました（${cf.name}）', 'body': note, 'important': false, 'recipients': [x['tid']], 'createdAt': now(), 'by': '${m.dept} ${m.role}'});
    audit(m.name, '学会出張の差し戻し', '${_who('${x['tid']}')} ${cf.name}', '承認待ち', '差し戻し');
  }

  int approveSettle(Staff m, String id) {
    final x = d['trip']![id]!, cf = confById('${x['cf']}');
    final pay = parseDateKey(dateKey(now() + 3 * dayMs)) + 9 * hourMs;
    put('trip', id, {...x, 'status': 'paid', 'paidAt': pay, 'paidBy': m.name});
    put('notices', 'TRP_$id', {'id': 'TRP_$id', 'type': 'notice', 'staff': true, 'title': '旅費の精算が完了しました（${yen(tripCost(x))}）', 'body': '${fmtMd(pay)}に給与振込口座へ振り込みます。研究費（${x['fund']}）から執行しました。', 'important': false, 'recipients': [x['tid']], 'createdAt': now(), 'by': '経理課'});
    audit(m.name, '旅費精算の承認', '${_who('${x['tid']}')} ${cf.name}', '確認待ち', yen(tripCost(x)));
    return pay;
  }

  void returnSettle(Staff m, String id) {
    final x = d['trip']![id]!;
    const note = '領収書の宛名が個人名になっています。大学名の領収書で再提出してください。';
    put('trip', id, {...x, 'status': 'ok', 'settle': null, 'settleAt': null, 'settleBack': note});
    final nid = uid('N');
    put('notices', nid, {'id': nid, 'type': 'notice', 'staff': true, 'title': '旅費精算の差し戻し', 'body': note, 'important': false, 'recipients': [x['tid']], 'createdAt': now(), 'by': '経理課'});
    audit(m.name, '旅費精算の差し戻し', _who('${x['tid']}'), '確認待ち', '差し戻し');
  }

  List<MapEntry<String, Doc>> tripsAll() {
    int rank(Doc x) => x['status'] == 'req' || x['status'] == 'settle' ? 0 : 1;
    return d['trip']!.entries.toList()..sort((a, b) => rank(a.value) != rank(b.value) ? rank(a.value) - rank(b.value) : asInt(b.value['at']).compareTo(asInt(a.value['at'])));
  }

  // ================= オープンキャンパス =================
  List<Doc>? _ocSeed;
  List<Doc> get ocSeed {
    if (_ocSeed != null) return _ocSeed!;
    const sur = ['佐藤', '鈴木', '高橋', '田中', '渡辺', '伊藤', '山本', '中村', '小林', '吉田', '山田', '松本', '林', '清水', '森', '池田', '橋本', '石川'];
    const giv = ['葵', '湊', '陽菜', '蒼', '結菜', '樹', '凛', '朝陽', '芽依', '律', '紬', '颯', '澪', '晴', '杏', '奏', '心春', '新'];
    final out = <Doc>[];
    for (var di = 0; di < ocDates.length; di++) {
      final dk = ocDates[di];
      final n = 90 + fnv(dk) % 50;
      for (var i = 0; i < n; i++) {
        final h = fnv('$dk#$i');
        final pr = <String>[if (h % 10 < 8) 'P1', h % 2 == 1 ? 'P2' : 'P3', if (h % 3 == 0) 'P6', (h >> 3) % 2 == 1 ? 'P4' : 'P5', if (h % 5 == 0) 'P7'];
        out.add({'id': 'OC27-${di + 1}${(101 + i).toString().padLeft(3, '0')}', 'dk': dk, 'name': '${sur[(h >> 2) % sur.length]} ${giv[(h >> 5) % giv.length]}', 'school': ocSchools[(h >> 4) % ocSchools.length], 'grade': ocGrades[(h >> 6) % 4], 'comp': (h >> 7) % 3, 'progs': pr, 'status': 'ok', 'at': baseTime - ((h >> 8) % 30) * dayMs, 'seed': true});
      }
    }
    return _ocSeed = out;
  }

  List<Doc> ocAll() => [for (final r in ocSeed) d['ocx']![r['id']] == null ? r : {...r, ...d['ocx']![r['id']]!}, ...d['oc']!.values];
  int ocCount(String dk, String pid) => ocAll().where((r) => r['dk'] == dk && r['status'] == 'ok' && asList(r['progs']).contains(pid)).length;
  int ocCap(String dk, String pid) {
    final o = d['occap']!['${dk}_$pid'];
    if (o != null) return asInt(o['cap']);
    if (dk == '2027-08-07' && pid == 'P6') return ocSeed.where((r) => r['dk'] == dk && asList(r['progs']).contains('P6')).length;
    return ocProg(pid).cap;
  }

  int ocLeft(String dk, String pid) => ocCap(dk, pid) - ocCount(dk, pid);
  String? get ocGuestId => d['meta']!['ocGuest']?['id'] as String?;
  Doc? get myOc {
    final r = d['oc']![ocGuestId];
    return r == null || r['status'] == 'cancel' ? null : r;
  }

  List<Doc> ocNotes(Doc r) {
    final out = <Doc>[...asList(r['notes']).map(asDoc)];
    for (final m in d['ocmsg']!.values) {
      if (m['dk'] == r['dk'] && asInt(m['at']) >= asInt(r['at'])) out.add(m);
    }
    final rem = ocDay('${r['dk']}') - 12 * hourMs;
    if (now() >= rem && now() < ocDay('${r['dk']}') + dayMs) {
      out.add({'title': '明日はオープンキャンパスです', 'body': '${fmtMd(ocDay('${r['dk']}'))} 9:30から正門で受付します。予約番号 ${r['id']} の受付票（QR）を表示してお越しください。雨天でも開催します。', 'at': rem, 'by': '入試広報課'});
    }
    return out..sort((a, b) => asInt(b['at']).compareTo(asInt(a['at'])));
  }

  int ocWaitNo(Doc r, String pid) {
    final q = d['oc']!.values.where((x) => x['dk'] == r['dk'] && x['status'] != 'cancel' && asList(x['wait']).contains(pid)).toList()..sort((a, b) => asInt(a['at']).compareTo(asInt(b['at'])));
    return q.indexWhere((x) => x['id'] == r['id']) + 1;
  }

  void ocPromote(String dk) {
    for (final p in ocProgs) {
      var left = ocLeft(dk, p.id);
      if (left <= 0) continue;
      final q = d['oc']!.values.where((x) => x['dk'] == dk && x['status'] != 'cancel' && asList(x['wait']).contains(p.id)).toList()..sort((a, b) => asInt(a['at']).compareTo(asInt(b['at'])));
      for (final x in q) {
        if (left <= 0) break;
        left--;
        put('oc', '${x['id']}', {
          ...x,
          'progs': [...asList(x['progs']), p.id],
          'wait': asList(x['wait']).where((w) => w != p.id).toList(),
          'notes': [...asList(x['notes']), {'title': 'キャンセル待ちから予約に切り替わりました', 'body': '「${p.name}」（${p.from}〜）に空きが出たため、予約が確定しました。', 'at': now(), 'by': '入試広報課'}],
        });
      }
    }
  }

  String ocBook(String dk, Doc info, List<String> progs, List<String> wait) {
    final id = 'OC27-${ocDates.indexOf(dk) + 1}${(500 + d['oc']!.length + fnv('${info['name']}${now()}') % 400).toString().padLeft(3, '0')}';
    put('oc', id, {...info, 'id': id, 'dk': dk, 'progs': progs, 'wait': wait, 'status': 'ok', 'at': now(), 'notes': []});
    put('meta', 'ocGuest', {'id': id});
    return id;
  }

  void ocUpdate(String id, List<String> progs, List<String> wait) {
    final r = d['oc']![id]!;
    put('oc', id, {...r, 'progs': progs, 'wait': wait, 'editedAt': now()});
    ocPromote('${r['dk']}');
  }

  void ocCancel(String id) {
    final r = d['oc']![id]!;
    put('oc', id, {...r, 'status': 'cancel', 'cancelAt': now()});
    ocPromote('${r['dk']}');
  }

  bool ocFind(String id, String email) {
    final r = d['oc']![id.toUpperCase()];
    if (r == null || '${r['email']}'.toLowerCase() != email.toLowerCase() || r['status'] == 'cancel') return false;
    put('meta', 'ocGuest', {'id': id.toUpperCase()});
    return true;
  }

  /// 当日受付。結果のメッセージを返す
  String ocCheckin(String id) {
    final r = ocAll().where((x) => x['id'] == id).firstOrNull;
    if (r == null) return '予約番号が見つかりません';
    if (r['status'] == 'cancel') return 'この予約はキャンセルされています';
    if (r['checkin'] != null) return '${r['id']} はすでに受付済みです（${fmtHm(asInt(r['checkin']))}）';
    if (r['seed'] == true) {
      put('ocx', id, {...?d['ocx']![id], 'checkin': now()});
    } else {
      put('oc', id, {...r, 'checkin': now()});
    }
    return '${r['id']} ${r['name']}さんを受付しました${asInt(r['comp']) > 0 ? '（同伴 ${r['comp']}名）' : ''}';
  }

  String ocScan(String dk) {
    final r = d['oc']!.values.where((r) => r['dk'] == dk && r['status'] == 'ok' && r['checkin'] == null).firstOrNull ?? ocAll().where((r) => r['dk'] == dk && r['status'] == 'ok' && r['checkin'] == null).firstOrNull;
    return r == null ? '受付していない予約はありません' : ocCheckin('${r['id']}');
  }

  void ocRaiseCap(Staff m, String dk, String pid) {
    put('occap', '${dk}_$pid', {'cap': ocCap(dk, pid) + 10});
    ocPromote(dk);
    audit(m.name, 'オープンキャンパスの定員変更', ocProg(pid).name, '', '${ocCap(dk, pid)}席');
  }

  int ocMessage(Staff m, String dk, String title, String body) {
    put('ocmsg', uid('OM'), {'dk': dk, 'title': title, 'body': body, 'at': now(), 'by': '入試広報課'});
    final n = ocAll().where((r) => r['dk'] == dk && r['status'] == 'ok').length;
    audit(m.name, 'オープンキャンパス参加者への一斉連絡', title, '', '$n組');
    return n;
  }

  String ocCsv(Staff m, String dk) {
    final rows = [
      ['予約番号', '氏名', '高校', '学年', '同伴', 'プログラム', '状態', '受付時刻'],
      for (final r in ocAll().where((r) => r['dk'] == dk)) ['${r['id']}', '${r['name']}', '${r['school']}', '${r['grade']}', '${r['comp']}', asList(r['progs']).map((p) => ocProg('$p').name).join(' / '), r['status'] == 'cancel' ? 'キャンセル' : '予約', r['checkin'] == null ? '' : fmtHm(asInt(r['checkin']))],
    ];
    audit(m.name, '申込者一覧のCSV出力', fmtMd(ocDay(dk)), '', '${rows.length - 1}件');
    return rows.map((r) => r.map((c) => '"${c.replaceAll('"', '""')}"').join(',')).join('\r\n');
  }

  String? simulateOcCancel() {
    final r = ocAll().where((x) => x['seed'] == true && x['dk'] == '2027-08-07' && x['status'] == 'ok' && asList(x['progs']).contains('P6')).firstOrNull;
    if (r == null) return null;
    put('ocx', '${r['id']}', {...?d['ocx']![r['id']], 'status': 'cancel'});
    ocPromote('2027-08-07');
    return '${r['id']}（${r['name']}さん）';
  }

  void addFeedback(Doc f) => put('fb', uid('F'), {...f, 'at': now(), 'real': DateTime.now().millisecondsSinceEpoch});
}
