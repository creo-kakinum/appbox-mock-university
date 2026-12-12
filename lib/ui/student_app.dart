import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/master.dart';
import '../ai/ai_engine.dart';
import '../data/store.dart';
import '../env.dart';
import 'common.dart';

Set<String>? _seen;

/// 学生向けスマホアプリ（REQ-UNI-001〜011）
class StudentApp extends StatefulWidget {
  const StudentApp({super.key});
  @override
  State<StudentApp> createState() => _StudentAppState();
}

class _Sub {
  final String kind;
  final String? id;
  const _Sub(this.kind, [this.id]);
}

class _StudentAppState extends State<StudentApp> {
  String? sid;
  bool idp = false;
  int tab = 0;
  _Sub? sub;
  String? chatId;
  bool busy = false;
  String? streamText;
  bool unreadOnly = false;
  String libQ = '';
  String certKind = '在学証明書', certMethod = '証明書自動発行機（学内）', certPay = '学内電子マネー';
  int certN = 1;
  int? svyPick;
  // 表示を管理Webに切り替えている間に届いた連絡も、学生アプリに戻ったときに通知として出す
  Set<String>? get seen => _seen;
  set seen(Set<String>? v) => _seen = v;
  Doc? push;
  Timer? pushTimer;
  final askCtl = TextEditingController();
  final scrollCtl = ScrollController();

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      if (mockStudent.value != null) {
        _onMockUser(); // URLや上の帯で指定された学生を優先
        return;
      }
      setState(() => sid = p.getString('stu-sid'));
      mockStudent.value = sid;
    });
    mockStudent.addListener(_onMockUser);
  }

  /// 上の帯でユーザーが選ばれたら、ログイン手順なしでその学生に切り替える
  Future<void> _onMockUser() async {
    final v = mockStudent.value;
    if (v == sid) return;
    if (v == null) {
      await _logout();
      return;
    }
    final a = st.acct(v);
    if (a['consentVer'] == null || a['notif'] == null) {
      st.put('acct', v, {...a, 'consentVer': st.termsVer, 'consentAt': a['consentAt'] ?? st.now(), 'notif': a['notif'] ?? 'granted'});
    }
    final p = await SharedPreferences.getInstance();
    await p.setString('stu-sid', v);
    if (!mounted) return;
    setState(() {
      sid = v;
      idp = false;
      tab = 0;
      sub = null;
      chatId = null;
      seen = null;
      push = null;
    });
    toast(context, '${st.stu(v)?.name ?? v}さんの画面に切り替えました');
  }

  @override
  void dispose() {
    mockStudent.removeListener(_onMockUser);
    pushTimer?.cancel();
    askCtl.dispose();
    scrollCtl.dispose();
    super.dispose();
  }

  void _setId(String id) => WidgetsBinding.instance.addPostFrameCallback((_) => currentScreenId.value = id);

  /// 新しい連絡が来たら通知バナーを出す。通知を許可していない場合は一覧だけに出る（REQ-UNI-002-AC01）
  void _checkPush() {
    if (sid == null || st.acct(sid!)['consentVer'] == null) return;
    final keys = <String>[];
    for (final n in st.myNotices(sid!)) {
      keys.add('${n['id']}');
      final rs = asList(n['renotify']);
      for (var i = 0; i < rs.length; i++) {
        if (asList(asDoc(rs[i])['sids']).contains(sid)) keys.add('${n['id']}:r$i');
      }
    }
    if (seen == null) {
      seen = keys.toSet();
      return;
    }
    for (final k in keys) {
      if (seen!.contains(k)) continue;
      seen!.add(k);
      if (st.acct(sid!)['notif'] != 'granted') continue;
      final n = st.notice(k.split(':').first);
      if (n == null) continue;
      final title = '${k.contains(':r') ? '【再通知】' : ''}${n['title']}';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        HapticFeedback.mediumImpact();
        setState(() => push = {...n, 'title': title});
        pushTimer?.cancel();
        pushTimer = Timer(const Duration(seconds: 6), () {
          if (mounted) setState(() => push = null);
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StoreBuilder(builder: (context) {
      _checkPush();
      return Stack(children: [
        Positioned.fill(child: _screen(context)),
        if (push != null)
          Positioned(
            left: 8,
            right: 8,
            top: 8,
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() {
                  sub = _Sub('notice', '${push!['id']}');
                  push = null;
                }),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 34, height: 34, decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(8)), alignment: Alignment.center, child: const Text('さ', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Muted('学生アプリ・今'),
                        Text('${push!['title']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('${push!['body'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  PreferredSizeWidget _bar(String title, {bool back = false, List<Widget> actions = const []}) => AppBar(
        title: Text(title),
        automaticallyImplyLeading: false,
        leading: back ? IconButton(icon: const Icon(Icons.arrow_back), tooltip: '戻る', onPressed: () => setState(() => sub = null)) : null,
        actions: actions,
      );

  Widget _page(String title, Widget body, {bool back = false, List<Widget> actions = const [], Widget? bottom}) =>
      Scaffold(appBar: _bar(title, back: back, actions: actions), body: body, bottomNavigationBar: bottom);

  Widget _screen(BuildContext context) {
    if (!st.ready) return const Center(child: CircularProgressIndicator());
    if (sid == null) return idp ? _idp() : _login();
    final s = st.stu(sid);
    if (s == null || !st.alive(sid!)) {
      _setId('STU-DELETED');
      return _page('アカウント', Padding(padding: const EdgeInsets.all(16), child: Column(children: [const Text('このアカウントは削除されています。個人データは削除済みです。'), TextButton(onPressed: _logout, child: const Text('ログイン画面へ'))])));
    }
    final a = st.acct(sid!);
    if (asInt(a['consentVer']) < st.termsVer) return _consent(asInt(a['consentVer']) > 0);
    if (a['notif'] == null) return _notif();
    Widget body;
    if (sub != null) {
      _setId('STU-${sub!.kind.toUpperCase()}');
      switch (sub!.kind) {
        case 'notice':
          return _noticeDetail(sub!.id!);
        case 'kb':
          return _kbDetail(sub!.id!);
        case 'resv':
          return _resv();
        case 'hist':
          return _hist();
        case 'terms':
          return _page('利用規約・プライバシー', ListView(padding: const EdgeInsets.all(16), children: [_terms(), Muted('同意済み：第${a['consentVer']}版')]), back: true);
        case 'del':
          return _delete();
        case 'lib':
          return _library();
        case 'cert':
          return _certs();
        case 'cpn':
          return _coupons(s);
        case 'cpnUse':
          return _couponUse(s, sub!.id!);
      }
    }
    const ids = ['STU-IDCARD', 'STU-TIMETABLE', 'STU-NOTICES', 'STU-AICHAT', 'STU-MENU'];
    _setId(ids[tab]);
    switch (tab) {
      case 0:
        body = _idCard(s);
      case 1:
        body = _timetable(s);
      case 2:
        body = _noticeList();
      case 3:
        body = _chat();
      default:
        body = _menu();
    }
    final unread = st.myNotices(sid!).where((n) => !st.isRead(n, sid!)).length;
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.badge_outlined), label: '学生証'),
          const NavigationDestination(icon: Icon(Icons.calendar_month_outlined), label: '時間割'),
          NavigationDestination(icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_outlined)), label: 'お知らせ'),
          const NavigationDestination(icon: Icon(Icons.chat_outlined), label: 'AI相談'),
          const NavigationDestination(icon: Icon(Icons.menu), label: 'メニュー'),
        ],
      ),
    );
  }

  // ---------- ログイン（模擬SSO：REQ-UNI-011） ----------
  Widget _login() {
    _setId('STU-LOGIN');
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        final heroH = (c.maxHeight * .42).clamp(240.0, 360.0).toDouble();
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: Column(children: [
              SizedBox(height: heroH, width: double.infinity, child: CustomPaint(painter: CampusPainter())),
              Transform.translate(
                offset: const Offset(0, -32),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
                  child: Column(children: [
                    Transform.translate(
                      offset: const Offset(0, -30),
                      child: Container(
                        width: 72,
                        height: 72,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x3310281F), blurRadius: 24, offset: Offset(0, 10))]),
                        child: const Text('さ', style: TextStyle(color: brand, fontSize: 32, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const Muted('SAKURA GAKUIN UNIVERSITY'),
                    const SizedBox(height: 6),
                    Text('学生アプリへようこそ', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    const Muted('学生証・時間割・大学からの連絡・相談を、ひとつのアプリで。'),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x660D5C4B), blurRadius: 16, offset: Offset(0, 8), spreadRadius: -6)]),
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Colors.transparent, shadowColor: Colors.transparent, minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                          onPressed: () => setState(() => idp = true),
                          child: const Text('大学アカウントでログイン', style: TextStyle(fontSize: 16)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Muted('大学のシングルサインオン（SSO）で安全にログインします'),
                  ]),
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  String idpUser = testStudents.first.id;
  final idpPw = TextEditingController(text: 'test');
  String? idpErr;
  Widget _idp() {
    _setId('STU-LOGIN-SSO');
    return _page(
      '認証基盤（模擬SSO）',
      ListView(padding: const EdgeInsets.all(16), children: [
        const Muted('テスト用アカウント（架空）を選んでください。パスワードは test です。'),
        const SizedBox(height: 12),
        Pick<String>(label: 'アカウント', value: idpUser, items: {for (final s in testStudents) s.id: '${s.id} ${s.name}（${s.fac}${s.year}年）'}, onChanged: (v) => setState(() => idpUser = v)),
        const SizedBox(height: 12),
        TextField(controller: idpPw, obscureText: true, decoration: InputDecoration(labelText: 'パスワード', errorText: idpErr)),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () async {
            if (idpPw.text != 'test') {
              setState(() => idpErr = 'パスワードが違います（テスト用は test）');
              return;
            }
            if (!st.alive(idpUser)) {
              setState(() => idpErr = 'このアカウントは削除されています');
              return;
            }
            final p = await SharedPreferences.getInstance();
            await p.setString('stu-sid', idpUser);
            st.put('acct', idpUser, {...st.acct(idpUser), 'loginAt': st.now()});
            setState(() {
              sid = idpUser;
              idp = false;
              tab = 0;
              seen = null;
              idpErr = null;
              idpPw.text = 'test';
            });
            mockStudent.value = idpUser;
          },
          child: const Text('サインイン'),
        ),
        TextButton(onPressed: () => setState(() => idp = false), child: const Text('キャンセル')),
      ]),
    );
  }

  Future<void> _logout() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('stu-sid'); // 端末内の認証情報と個人データを消去（REQ-UNI-003-AC01）
    setState(() {
      sid = null;
      sub = null;
      chatId = null;
      seen = null;
      push = null;
    });
    mockStudent.value = null;
    if (mounted) toast(context, 'ログアウトしました。端末内の認証情報と個人データを消去しました');
  }

  // ---------- 同意・通知 ----------
  Widget _terms() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('利用規約（第${st.termsVer}版）', style: const TextStyle(fontWeight: FontWeight.bold)),
            const Text('本アプリは学生証の提示、大学からの連絡、学生相談のために利用します。'),
            const SizedBox(height: 8),
            const Text('プライバシーポリシー', style: TextStyle(fontWeight: FontWeight.bold)),
            const Text('学籍番号・氏名・所属・履修情報を、連絡の配信と相談対応の目的に限り利用します。AI相談では学籍番号・氏名を生成AIに送信しません。アカウント削除はアプリ内から申請できます。'),
            if (st.termsVer >= 2) Padding(padding: const EdgeInsets.only(top: 8), child: Text('第${st.termsVer}版の改訂内容：${st.termsNote}', style: const TextStyle(color: caution, fontWeight: FontWeight.bold))),
          ]),
        ),
      );

  bool agree = false;
  Widget _consent(bool re) {
    _setId('STU-CONSENT');
    return _page(
      re ? '規約が改訂されました' : 'はじめに',
      ListView(padding: const EdgeInsets.all(16), children: [
        Text(re ? '利用規約が改訂されました。改訂内容を確認し、再度同意してください。' : 'ご利用の前に利用規約とプライバシーポリシーをご確認ください。'),
        const SizedBox(height: 8),
        _terms(),
        CheckboxListTile(value: agree, onChanged: (v) => setState(() => agree = v ?? false), title: const Text('内容を確認し、同意します'), controlAffinity: ListTileControlAffinity.leading),
        FilledButton(
          onPressed: () {
            if (!agree) {
      toast(context, '同意のチェックを入れてください');
      return;
    }
            st.consent(sid!);
            agree = false;
          },
          child: const Text('同意して進む'),
        ),
      ]),
    );
  }

  Widget _notif() {
    _setId('STU-NOTIF');
    return _page(
      '通知の設定',
      ListView(padding: const EdgeInsets.all(16), children: [
        const Text('通知を許可してください', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('本アプリは次の連絡をスマホへお知らせします。\n・休講・教室変更（15分以内）\n・課題の締切24時間前のお知らせ\n・大学からの重要連絡\n・窓口からの相談の回答'),
        const SizedBox(height: 8),
        const Muted('許可しない場合も、アプリ内の「お知らせ」で同じ内容を確認できます。'),
        const SizedBox(height: 16),
        FilledButton(onPressed: _askNotif, child: const Text('次へ')),
      ]),
    );
  }

  Future<void> _askNotif() async {
    // OSの通知許可ダイアログを模擬する（実際のOS通知は使わない）
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('“学生アプリ”は通知を送信します。よろしいですか？'),
        content: const Muted('通知方法は、テキスト、サウンド、アイコンバッジが利用できる可能性があります。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('許可しない')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('許可')),
        ],
      ),
    );
    if (r == null) return;
    st.setNotif(sid!, r);
    if (mounted) toast(context, r ? '通知を許可しました' : '通知は許可されていません。お知らせ一覧で確認できます');
  }

  // ---------- 学生証（REQ-UNI-005） ----------
  Widget _idCard(Student s) {
    if (st.isAlumni(s.id)) return _alumni(s);
    final unread = st.myNotices(sid!).where((n) => n['important'] == true && !st.isRead(n, sid!)).toList();
    return _page(
      'デジタル学生証',
      ListView(padding: const EdgeInsets.all(14), children: [
        IdCardShell(
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('$univName　学生証', style: TextStyle(fontSize: 11, color: Colors.white70)),
              const SizedBox(height: 10),
              Row(children: [
                Container(
                  width: 78,
                  height: 96,
                  decoration: BoxDecoration(color: HSLColor.fromAHSL(1, (fnv(s.id) % 360).toDouble(), .3, .86).toColor(), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white70, width: 2)),
                  child: Icon(Icons.person, size: 64, color: HSLColor.fromAHSL(1, (fnv(s.id) % 360).toDouble(), .25, .55).toColor()),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('氏名', style: TextStyle(fontSize: 11, color: Colors.white70)),
                    Text(s.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const Text('学籍番号', style: TextStyle(fontSize: 11, color: Colors.white70)),
                    Text(s.id, style: const TextStyle(fontSize: 17, letterSpacing: 1)),
                    Text('${s.fac} ${s.year}年　有効期限 2028/03/31', style: const TextStyle(fontSize: 11, color: Colors.white70)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(99)),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.circle, size: 7, color: Color(0xFF7CF2C6)), SizedBox(width: 5), Text('在学中', style: TextStyle(fontSize: 11))]),
                    ),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              ValueListenableBuilder<int>(
                valueListenable: st.clock,
                builder: (c, v, _) {
                  final left = 60 - (st.now() % 60000) ~/ 1000;
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      QrImageView(data: st.qrToken(sid!, st.qrWin()), size: 132, backgroundColor: Colors.white, padding: EdgeInsets.zero),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('本人確認用QR', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                          const Text('60秒ごとに更新。画面の撮影画像では認証できません。', style: TextStyle(color: Colors.black54, fontSize: 12)),
                          const SizedBox(height: 6),
                          Text('更新まで $left 秒', style: const TextStyle(color: Colors.black87, fontSize: 13)),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(value: left / 60, color: brand, backgroundColor: const Color(0xFFE3EBE8)),
                        ]),
                      ),
                    ]),
                  );
                },
              ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        _quickActions(),
        const SizedBox(height: 14),
        _briefing(s),
        const SizedBox(height: 14),
        Row(children: [const Text('未読の重要連絡', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(width: 6), if (unread.isNotEmpty) Tag('${unread.length}件', color: alert)]),
        const SizedBox(height: 6),
        if (unread.isEmpty) const Muted('未読の重要連絡はありません。'),
        ...unread.map(_noticeTile),
        const SizedBox(height: 10),
        const Text('今日の授業', style: TextStyle(fontWeight: FontWeight.bold)),
        ..._today(s),
        const SizedBox(height: 10),
        _moodCard(),
      ]),
    );
  }

  List<Widget> _today(Student s) {
    final d = jst(st.now()).weekday - 1;
    final cs = courses.where((c) => c.day == d && isEnrolled(s, c)).toList()..sort((a, b) => a.period - b.period);
    if (d > 4 || cs.isEmpty) return [const Muted('今日の授業はありません。')];
    return cs.map((c) {
      final x = st.slotState(c, d);
      final done = st.attended(c.id, dateKey(st.now()), sid!);
      return Card(
        child: ListTile(
          leading: Text('${c.period}限\n${periodTimes[c.period - 1]}', textAlign: TextAlign.center),
          title: Row(children: [Flexible(child: Text(c.name)), if (x.cancelled) const Tag('休講', color: alert)]),
          subtitle: Text('${x.moved ? '【教室変更】' : ''}${x.room}　${c.teacher}'),
          trailing: x.cancelled ? null : (done ? const Tag('出席済み') : FilledButton(onPressed: () => _attend(c), child: const Text('出席する'))),
        ),
      );
    }).toList();
  }

  // ---------- 時間割（REQ-UNI-006） ----------
  Widget _timetable(Student s) {
    final ws = st.weekStart();
    final cs = Theme.of(context).colorScheme;
    final rows = <TableRow>[
      TableRow(children: [const SizedBox(), for (var d = 0; d < 5; d++) Padding(padding: const EdgeInsets.all(2), child: Text('${dayNames[d]}\n${fmtMd(ws + d * dayMs).split('(').first}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)))]),
    ];
    for (var p = 1; p <= 5; p++) {
      rows.add(TableRow(children: [
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('$p', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))),
        for (var d = 0; d < 5; d++)
          Builder(builder: (_) {
            Course? c;
            for (final x in courses) {
              if (x.day == d && x.period == p && isEnrolled(s, x)) c = x;
            }
            if (c == null) return Container(height: 66, margin: const EdgeInsets.all(1.5), decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(8)));
            final x = st.slotState(c, d);
            return Container(
              height: 66,
              margin: const EdgeInsets.all(1.5),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: x.cancelled ? alert.withValues(alpha: .15) : cs.primaryContainer,
                border: x.moved ? Border.all(color: caution, width: 2) : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('${c.name}\n${x.room}${x.cancelled ? '\n休講' : ''}', style: TextStyle(fontSize: 10, height: 1.25, decoration: x.cancelled ? TextDecoration.lineThrough : null), overflow: TextOverflow.fade),
            );
          }),
      ]));
    }
    final asg = st.myAssign(sid!);
    return _page(
      '時間割',
      ListView(padding: const EdgeInsets.all(10), children: [
        Table(columnWidths: const {0: FixedColumnWidth(20)}, children: rows),
        const SizedBox(height: 6),
        const Muted('黄色の枠は教室変更、赤は休講です。'),
        const SizedBox(height: 10),
        ..._attSummary(s),
        const SizedBox(height: 10),
        const Text('課題（LMS）', style: TextStyle(fontWeight: FontWeight.bold)),
        if (asg.isEmpty) const Muted('課題はありません。'),
        ...asg.map((a) {
          final due = asInt(a['due']);
          return Card(
            child: ListTile(
              title: Text('${a['title']}'),
              subtitle: Text('${courseById(a['courseId'] as String?)?.name ?? ''}・${a['src']}\n締切 ${fmtDt(due)}（${due > st.now() ? 'あと${dur(due - st.now())}' : '締切済み'}）'),
              trailing: st.submitted(a, sid!) ? const Tag('提出済み') : const Tag('未提出', color: alert),
            ),
          );
        }),
      ]),
      actions: [Padding(padding: const EdgeInsets.only(right: 12), child: Center(child: Muted('${fmtMd(ws)}週')))],
    );
  }

  // ---------- お知らせ（REQ-UNI-007/008） ----------
  Widget _noticeTile(Doc n) {
    final r = st.isRead(n, sid!);
    final imp = n['important'] == true;
    return Card(
      shape: !r && imp ? RoundedRectangleBorder(side: const BorderSide(color: alert), borderRadius: BorderRadius.circular(12)) : null,
      child: ListTile(
        onTap: () => setState(() => sub = _Sub('notice', '${n['id']}')),
        leading: Icon(Icons.circle, size: 10, color: r ? Colors.transparent : alert),
        minLeadingWidth: 10,
        title: Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Tag(typeLabel[n['type']] ?? '', color: n['type'] == 'cancel' ? alert : (n['type'] == 'room' || n['type'] == 'remind' ? caution : null)),
          if (imp) const Tag('重要', color: alert),
          Text('${fmtDt(asInt(n['createdAt']))}・${n['by'] ?? ''}', style: const TextStyle(fontSize: 12)),
        ]),
      ),
    );
  }

  Widget _noticeList() {
    final all = st.myNotices(sid!);
    final ns = unreadOnly ? all.where((n) => !st.isRead(n, sid!)).toList() : all;
    return _page(
      'お知らせ',
      ns.isEmpty ? Center(child: Muted(unreadOnly ? '未読のお知らせはありません。' : 'お知らせはありません。')) : ListView(padding: const EdgeInsets.all(10), children: ns.map(_noticeTile).toList()),
      actions: [
        if (st.acct(sid!)['notif'] == 'denied') const Center(child: Tag('通知オフ')),
        TextButton(onPressed: () => setState(() => unreadOnly = !unreadOnly), child: Text(unreadOnly ? 'すべて表示' : '未読のみ')),
      ],
    );
  }

  Widget _noticeDetail(String id) {
    final n = st.notice(id);
    if (n == null) return _page('お知らせ', const Center(child: Text('削除されました')), back: true);
    final r = st.isRead(n, sid!);
    if (n['important'] != true && !r) WidgetsBinding.instance.addPostFrameCallback((_) => st.markRead(n, sid!));
    final c = courseById(n['courseId'] as String?);
    return _page(
      typeLabel[n['type']] ?? 'お知らせ',
      ListView(padding: const EdgeInsets.all(14), children: [
        if (n['important'] == true) const Align(alignment: Alignment.centerLeft, child: Tag('重要', color: alert)),
        Text('${n['title']}', style: Theme.of(context).textTheme.titleLarge),
        Muted('${fmtDt(asInt(n['createdAt']))}・${n['by'] ?? ''}'),
        const SizedBox(height: 10),
        if ((n['type'] == 'cancel' || n['type'] == 'room') && c != null) Text('${c.name}　${n['date']}${n['type'] == 'room' ? '\n変更後の教室：${n['room']}' : ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
        if (n['type'] == 'assign') Text('締切：${fmtDt(asInt(n['due']))}（${n['src']}）', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text('${n['body'] ?? ''}'),
        const SizedBox(height: 16),
        if (n['important'] == true)
          r
              ? Text('確認済み（${fmtDt(asInt(st.col('reads')['${n['id']}__$sid']?['at']))}）', style: const TextStyle(color: brand))
              : FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: alert),
                  onPressed: () {
                    st.markRead(n, sid!);
                    toast(context, '既読として記録しました');
                  },
                  child: const Text('内容を確認しました'),
                ),
        if (n['type'] == 'survey') _surveyBlock(n),
        if (n['type'] == 'coupon')
          FilledButton(style: FilledButton.styleFrom(backgroundColor: alert), onPressed: () => setState(() => sub = _Sub('cpnUse', '${n['cpId']}')), child: const Text('クーポンを開く')),
        if (n['type'] == 'reply')
          OutlinedButton(
              onPressed: () => setState(() {
                    chatId = '${n['consultId']}';
                    sub = null;
                    tab = 3;
                  }),
              child: const Text('相談を開く')),
      ]),
      back: true,
    );
  }

  // ---------- AI相談（REQ-UNI-009/010） ----------
  void _scrollEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scrollCtl.hasClients) scrollCtl.jumpTo(scrollCtl.position.maxScrollExtent);
      });

  Future<void> _ask(String q) async {
    q = q.trim();
    if (q.isEmpty || busy) return;
    if (q.length > 300) {
      toast(context, '質問は300文字以内で入力してください');
      return;
    }
    askCtl.clear();
    setState(() {
      busy = true;
      streamText = null;
    });
    _scrollEnd();
    final id = await st.ask(sid!, chatId, q, onThinking: (id) {
      if (mounted) setState(() => chatId = id);
    }, onText: (t) {
      if (!mounted) return;
      setState(() => streamText = t);
      _scrollEnd();
    });
    if (!mounted) return;
    setState(() {
      chatId = id;
      busy = false;
      streamText = null;
    });
    _scrollEnd();
  }

  Widget _aiBox(List<Widget> children, {Color? color, Border? border, String who = 'AI'}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, right: 24),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), gradient: who == 'AI' ? const LinearGradient(colors: [brandLight, brand]) : null, color: who == 'AI' ? null : caution),
          child: Text(who, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: color ?? cs.surface,
              border: border,
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomRight: Radius.circular(20), bottomLeft: Radius.circular(6)),
              boxShadow: const [BoxShadow(color: Color(0x1410281F), blurRadius: 10, offset: Offset(0, 3))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        ),
      ]),
    );
  }

  Widget _chips(List<String> qs) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: qs.map((q) => ActionChip(label: Text(q, style: const TextStyle(fontSize: 12)), onPressed: () => _ask(q))).toList()),
      );

  Widget _bubble(Doc x, Doc c, int index, bool last) {
    final cs = Theme.of(context).colorScheme;
    final role = x['role'];
    if (role == 'u') {
      return Align(alignment: Alignment.centerRight, child: Container(margin: const EdgeInsets.only(bottom: 10, left: 48), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11), decoration: const BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomLeft: Radius.circular(20), bottomRight: Radius.circular(6))), child: Text('${x['text']}', style: const TextStyle(color: Colors.white, height: 1.6))));
    }
    if (role == 'sys') return Padding(padding: const EdgeInsets.only(bottom: 8), child: Center(child: Muted('${x['text']}')));
    if (role == 's') return _aiBox([Text('${x['dept']}（職員）', style: const TextStyle(fontWeight: FontWeight.bold)), Text('${x['text']}')], color: caution.withValues(alpha: .12), border: Border.all(color: caution), who: '職員');
    final human = x['human'] == true, found = x['found'] == true, chat = x['kind'] == 'chat';
    final open = c['status'] == 'ai';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _aiBox([
        if (human) const Tag('有人確認が必要', color: caution),
        Text('${x['text']}'),
        if (asList(x['refs']).isNotEmpty)
          Wrap(spacing: 6, children: [
            for (final k in asList(x['refs']))
              if (st.kbGet('$k') != null) ActionChip(label: Text('根拠：${st.kbGet('$k')!['rule']}（第${st.kbGet('$k')!['ver']}版）', style: const TextStyle(fontSize: 12)), onPressed: () => setState(() => sub = _Sub('kb', '$k'))),
          ]),
        Muted('AI・応答 ${(asInt(x['ms']) / 1000).toStringAsFixed(1)}秒'),
        if (open && ((!found && !chat) || human))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FilledButton.tonal(
                onPressed: () {
                  final t = st.handoff(chatId!);
                  toast(context, '受付番号 $t で引き継ぎました');
                },
                child: const Text('窓口に引き継ぐ')),
          ),
        if (last && open && !chat && found && x['helpful'] == null)
          Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Muted('解決しましたか？'),
            OutlinedButton(
                onPressed: () {
                  st.setHelpful(chatId!, index, true);
                  toast(context, '解決してよかったです');
                },
                child: const Text('解決した')),
            OutlinedButton(
                onPressed: () {
                  st.setHelpful(chatId!, index, false);
                  final t = st.handoff(chatId!);
                  toast(context, '受付番号 $t で窓口に引き継ぎました');
                },
                child: const Text('まだ困っている')),
          ]),
        if (x['helpful'] == true) const Muted('フィードバックありがとうございます'),
      ]),
      if (last && open && !busy && asList(x['sugg']).isNotEmpty) _chips(asList(x['sugg']).map((e) => '$e').toList()),
    ]);
  }

  Widget _chat() {
    final c = chatId == null ? null : st.col('consults')[chatId];
    final msgs = c == null ? <dynamic>[] : asList(c['msgs']);
    final locked = c != null && c['status'] != 'ai';
    var lastA = -1;
    for (var i = 0; i < msgs.length; i++) {
      if (asDoc(msgs[i])['role'] == 'a') lastA = i;
    }
    final given = (st.stu(sid)?.name ?? '').split(' ').last;
    return _page(
      'AI学生相談',
      Column(children: [
        Expanded(
          child: ListView(controller: scrollCtl, padding: const EdgeInsets.all(12), children: [
            if (c == null) ...[
              _aiBox([Text('こんにちは、$givenさん。$univNameの学生相談AIです。\n履修や試験、学費、学生生活のことなど、気になることを気軽に聞いてくださいね。回答には根拠になった規程も表示します。')]),
              _chips(starterQuestions),
            ],
            for (var i = 0; i < msgs.length; i++) _bubble(asDoc(msgs[i]), c!, i, i == lastA),
            if (busy) _aiBox([streamText == null ? const _TypingDots() : Text('$streamText▍')]),
            if (locked)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('受付番号 ${c['ticket']}　${c['dept']}に引き継ぎ済み', style: const TextStyle(fontWeight: FontWeight.bold)),
                    Muted(c['status'] == 'answered' ? '職員から回答がありました' : '職員の回答をお待ちください'),
                    if (c['resv'] != null) Text('来訪予約：${fmtDt(asInt(c['resv']))}') else TextButton(onPressed: () => setState(() => sub = const _Sub('resv')), child: const Text('窓口の来訪予約をする')),
                  ]),
                ),
              ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: TextField(controller: askCtl, enabled: !locked, decoration: const InputDecoration(hintText: '質問を入力（個人情報は書かないでください）'), onSubmitted: _ask)),
              const SizedBox(width: 6),
              FilledButton(onPressed: locked || busy ? null : () => _ask(askCtl.text), child: const Text('送信')),
            ]),
          ),
        ),
      ]),
      actions: [TextButton(onPressed: busy ? null : () => setState(() => chatId = null), child: const Text('新しい相談'))],
    );
  }

  Widget _kbDetail(String key) {
    final k = st.kbGet(key);
    if (k == null) return _page('規程', const Center(child: Text('見つかりません')), back: true);
    return _page(
      '根拠の規程・FAQ',
      ListView(padding: const EdgeInsets.all(14), children: [
        Row(children: [Tag('${k['cat']}'), Tag('第${k['ver']}版', color: Colors.grey)]),
        const SizedBox(height: 8),
        Text('${k['title']}', style: Theme.of(context).textTheme.titleLarge),
        Muted('${k['rule']}・公開日 ${fmtYmd(asInt(k['pub']))}・担当 ${k['dept']}'),
        const SizedBox(height: 10),
        Text('${k['body']}'),
      ]),
      back: true,
    );
  }

  Widget _resv() {
    final c = st.col('consults')[chatId];
    if (c == null) return _page('来訪予約', const SizedBox(), back: true);
    final dept = '${c['dept']}';
    return _page(
      '窓口の来訪予約',
      ListView(padding: const EdgeInsets.all(14), children: [
        Text('$dept　受付番号 ${c['ticket']}', style: const TextStyle(fontWeight: FontWeight.bold)),
        const Muted('空いている時間を選んでください（30分）。'),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in st.slots())
            OutlinedButton(
              onPressed: st.slotTaken(dept, t, chatId!)
                  ? null
                  : () {
                      st.reserve(chatId!, t);
                      setState(() {
                        sub = null;
                        tab = 3;
                      });
                      toast(context, '${fmtDt(t)} に来訪予約しました');
                    },
              child: Text('${fmtMd(t)}\n${fmtHm(t)}${st.slotTaken(dept, t, chatId!) ? ' 満' : ''}', textAlign: TextAlign.center),
            ),
        ]),
      ]),
      back: true,
    );
  }

  Widget _hist() {
    final cs = st.myConsults(sid!);
    return _page(
      '相談履歴・受付状況',
      cs.isEmpty
          ? const Center(child: Muted('相談はまだありません。'))
          : ListView(
              padding: const EdgeInsets.all(10),
              children: cs.map((e) {
                final c = e.value;
                final first = asList(c['msgs']).isEmpty ? '' : '${asDoc(asList(c['msgs']).first)['text']}';
                return Card(
                  child: ListTile(
                    title: Text(first),
                    subtitle: Wrap(children: [
                      Text('${fmtDt(asInt(c['createdAt']))} '),
                      c['status'] == 'ai' ? const Tag('AIで回答', color: Colors.grey) : (c['status'] == 'answered' ? const Tag('回答あり') : const Tag('窓口対応中', color: caution)),
                      if (c['ticket'] != null) Text('${c['ticket']}'),
                    ]),
                    onTap: () => setState(() {
                      chatId = e.key;
                      sub = null;
                      tab = 3;
                    }),
                  ),
                );
              }).toList()),
      back: true,
    );
  }

  // ---------- メニュー・アカウント削除（REQ-UNI-003/004） ----------
  Widget _menu() {
    final a = st.acct(sid!);
    return _page(
      'メニュー',
      ListView(children: [
        ListTile(leading: const Icon(Icons.local_library_outlined), title: const Text('図書館'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('lib'))),
        ListTile(leading: const Icon(Icons.description_outlined), title: const Text('証明書の発行'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('cert'))),
        ListTile(leading: const Icon(Icons.confirmation_number_outlined), title: const Text('クーポン'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('cpn'))),
        ListTile(leading: const Icon(Icons.forum_outlined), title: const Text('相談履歴・受付状況'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('hist'))),
        ListTile(title: const Text('利用規約・プライバシーポリシー'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('terms'))),
        SwitchListTile(
          title: const Text('プッシュ通知'),
          subtitle: Text(a['notif'] == 'granted' ? '許可しています' : '許可していません（アプリ内のお知らせで確認できます）'),
          value: a['notif'] == 'granted',
          onChanged: (v) => v ? _askNotif() : st.setNotif(sid!, false),
        ),
        _shareCard(),
        ListTile(title: const Text('ログアウト'), onTap: _logout),
        ListTile(title: const Text('アカウントの削除', style: TextStyle(color: alert)), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('del'))),
        const Padding(padding: EdgeInsets.all(16), child: Muted('アプリ版 1.0.0')),
      ]),
    );
  }

  final delCtl = TextEditingController();
  Widget _delete() {
    final a = st.acct(sid!);
    return _page(
      'アカウントの削除',
      ListView(padding: const EdgeInsets.all(16), children: [
        if (a['deleteReq'] != null)
          Text('削除を受け付けました（${fmtDt(asInt(a['deleteReq']))}）。30日以内に個人データを削除し、完了をお知らせします。${Env.isMock ? '（モックでは模擬時刻で3日後に削除バッチが動きます）' : ''}')
        else ...[
          const Text('アカウントを削除すると、相談履歴・既読の記録などの個人データを30日以内に削除します。学籍の情報は大学の学務システムに残ります。'),
          const SizedBox(height: 12),
          TextField(controller: delCtl, decoration: const InputDecoration(labelText: '確認のため「削除」と入力してください')),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: alert),
            onPressed: () {
              if (delCtl.text.trim() != '削除') {
      toast(context, '「削除」と入力してください');
      return;
    }
              st.requestDelete(sid!);
              delCtl.clear();
              toast(context, '削除の申請を受け付けました');
            },
            child: const Text('削除を申請する'),
          ),
        ],
      ]),
      back: true,
    );
  }
}


// ---------- 追加機能（出席・図書館・証明書・クーポン・アンケート） ----------
extension _More on _StudentAppState {
  Future<void> _attend(Course c) async {
    final ctl = TextEditingController();
    String? err;
    await showDialog<void>(
      context: context,
      builder: (dc) => StatefulBuilder(
        builder: (dc, setS) => AlertDialog(
          title: const Text('出席の登録'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c.name}（${c.period}限・${c.room}）', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Muted('教室のスクリーンに表示されている4桁の出席コードを入力してください。'),
            const SizedBox(height: 10),
            TextField(controller: ctl, autofocus: true, keyboardType: TextInputType.number, maxLength: 4, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, letterSpacing: 8), decoration: InputDecoration(labelText: '出席コード', errorText: err)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dc), child: const Text('キャンセル')),
            FilledButton(
              onPressed: () {
                if (!st.recordAttendance(c.id, ctl.text, sid!)) {
                  setS(() => err = '出席コードが違います。教室のスクリーンを確認してください');
                  return;
                }
                Navigator.pop(dc);
                toast(context, '${c.name}の出席を登録しました');
              },
              child: const Text('登録する'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _attSummary(Student s) {
    final cs = courses.where((c) => isEnrolled(s, c)).toList();
    var low = false;
    final rows = <Widget>[const Text('出席状況', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(height: 6)];
    for (final c in cs) {
      final r = st.attStat(s, c);
      final p = r.n == 0 ? 1.0 : r.a / r.n;
      if (p < .7) low = true;
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(c.name, style: const TextStyle(fontSize: 13))), Text('${r.a}/${r.n}回（${(p * 100).round()}%）', style: TextStyle(fontSize: 13, color: p < .7 ? alert : null, fontWeight: p < .7 ? FontWeight.bold : null))]),
          const SizedBox(height: 3),
          LinearProgressIndicator(value: p, minHeight: 6, color: p < .7 ? alert : brand, borderRadius: BorderRadius.circular(99)),
        ]),
      ));
    }
    if (low) rows.add(const Text('出席率が70%を下回っている授業があります。単位の取得に影響する場合があります。', style: TextStyle(color: alert, fontSize: 12)));
    return rows;
  }

  Widget _library() {
    final ls = st.loans(sid!), t = st.now();
    return _page(
      '図書館',
      ListView(padding: const EdgeInsets.all(14), children: [
        Card(
          child: ListTile(
            title: const Text('入館', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('入館ゲートでは学生証のQRをかざします。'),
            trailing: OutlinedButton(onPressed: () => setState(() {
                  sub = null;
                  tab = 0;
                }), child: const Text('学生証')),
          ),
        ),
        Text('貸出中の本（${ls.length}冊）', style: const TextStyle(fontWeight: FontWeight.bold)),
        if (ls.isEmpty) const Muted('貸出中の本はありません。'),
        for (final l in ls)
          Card(
            child: ListTile(
              title: Text(l.book.title),
              subtitle: Text('${l.book.author}\n返却期限 ${fmtMd(l.due)}${l.due < t ? '（延滞中）' : l.due - t < 2 * dayMs ? '（まもなく期限）' : ''}', style: TextStyle(color: l.due < t ? alert : null)),
              trailing: l.renewed
                  ? const Tag('延長済み', color: Colors.grey)
                  : l.due < t
                      ? const Tag('延長不可', color: alert)
                      : OutlinedButton(
                          onPressed: () {
                            st.renew(sid!, l.book.id);
                            toast(context, '返却期限を${fmtMd(l.due + 14 * dayMs)}に延長しました');
                          },
                          child: const Text('2週間延長')),
            ),
          ),
        const SizedBox(height: 10),
        const Text('蔵書検索', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        TextField(decoration: const InputDecoration(hintText: '書名・著者で検索', prefixIcon: Icon(Icons.search)), onChanged: (v) => setState(() => libQ = v)),
        const SizedBox(height: 6),
        for (final b in catalog.where((b) => libQ.isEmpty || b.title.contains(libQ) || b.author.contains(libQ)))
          Card(
            child: ListTile(
              title: Text(b.title),
              subtitle: Text('${b.author}・${st.onLoan(b.id) ? '貸出中' : '貸出可（2階 開架）'}'),
              trailing: !st.onLoan(b.id)
                  ? null
                  : st.reserved(sid!, b.id)
                      ? const Tag('予約済み')
                      : OutlinedButton(
                          onPressed: () {
                            st.reserveBook(sid!, b.id);
                            toast(context, '予約しました。返却されたらお知らせします');
                          },
                          child: const Text('予約')),
            ),
          ),
      ]),
      back: true,
    );
  }

  Widget _certs() {
    final mine = st.myCerts(sid!);
    return _page(
      '証明書の発行',
      ListView(padding: const EdgeInsets.all(14), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Pick<String>(label: '種類', value: certKind, items: {for (final k in certKinds) '${k[0]}': '${k[0]}（${k[1] == 0 ? '無料' : '${k[1]}円'}）'}, onChanged: (v) => setState(() => certKind = v)),
              const SizedBox(height: 10),
              Pick<int>(label: '通数', value: certN, items: {for (var i = 1; i <= 5; i++) i: '$i通'}, onChanged: (v) => setState(() => certN = v)),
              const SizedBox(height: 10),
              Pick<String>(label: '受け取り方法', value: certMethod, items: {for (final m in certMethods) m: m}, onChanged: (v) => setState(() => certMethod = v)),
              const SizedBox(height: 10),
              Pick<String>(label: '支払い方法', value: certPay, items: {for (final m in payMethods) m: m}, onChanged: (v) => setState(() => certPay = v)),
              const SizedBox(height: 12),
              FilledButton(onPressed: _certConfirm, child: const Text('申請に進む')),
            ]),
          ),
        ),
        const Text('申請履歴', style: TextStyle(fontWeight: FontWeight.bold)),
        if (mine.isEmpty) const Muted('申請はまだありません。'),
        for (final e in mine)
          Card(
            child: ListTile(
              title: Text('${e.value['kind']} ×${e.value['n']}　${e.value['fee']}円'),
              subtitle: Text('${fmtDt(asInt(e.value['at']))}・${e.value['method']}${'${e.value['method']}'.contains('郵送') ? '' : '\n引換番号 ${e.value['code']}'}'),
              trailing: Tag('${e.value['status']}', color: ['受取済み', '発送済み'].contains(e.value['status']) ? Colors.grey : caution),
            ),
          ),
      ]),
      back: true,
    );
  }

  Future<void> _certConfirm() async {
    final fee = asInt(certKinds.firstWhere((k) => k[0] == certKind)[1]) * certN;
    final ok = await confirm(context, '申請内容の確認', '$certKind ×$certN通\n$certMethod\n支払い：$certPay\n\n$fee円', ok: fee > 0 ? '支払って申請する' : '申請する');
    if (!ok || !mounted) return;
    showDialog<void>(context: context, barrierDismissible: false, builder: (c) => const AlertDialog(content: Row(children: [CircularProgressIndicator(), SizedBox(width: 16), Expanded(child: Text('決済しています…'))])));
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    final id = st.requestCert(sid!, certKind, certN, certMethod, certPay);
    if (!mounted) return;
    Navigator.of(context).pop();
    final c = st.col('cert')[id]!;
    final mail = certMethod.contains('郵送');
    await showDialog<void>(
      context: context,
      builder: (dc) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: brand, size: 48),
        title: const Text('お支払いが完了しました'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('$fee円（$certPay）'),
          const SizedBox(height: 10),
          if (mail) const Text('3〜5日で郵送します。') else ...[const Text('引換番号'), Text('${c['code']}', style: const TextStyle(fontSize: 30, letterSpacing: 4, fontWeight: FontWeight.bold)), Muted('$certMethodで入力してください。')],
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(dc), child: const Text('閉じる'))],
      ),
    );
  }

  Widget _coupons(Student s) {
    final t = st.now();
    final list = st.coupons(s);
    return _page(
      'クーポン',
      ListView(padding: const EdgeInsets.all(14), children: [
        if (list.isEmpty) const Muted('使えるクーポンはありません。'),
        for (final c in list)
          Opacity(
            opacity: st.couponUsed(sid!, '${c['id']}') != null || asInt(c['until']) < t ? .55 : 1,
            child: Card(
              child: ListTile(
                onTap: () => setState(() => sub = _Sub('cpnUse', '${c['id']}')),
                leading: CircleAvatar(backgroundColor: alert.withValues(alpha: .15), child: const Icon(Icons.local_offer, color: alert)),
                title: Text('${c['title']}'),
                subtitle: Text('${c['shop']}・${fmtMd(asInt(c['until']))}まで${'${c['note']}'.isEmpty ? '' : '・${c['note']}'}'),
                trailing: st.couponUsed(sid!, '${c['id']}') != null ? const Tag('使用済み', color: Colors.grey) : (asInt(c['until']) < t ? const Tag('期限切れ', color: Colors.grey) : const Tag('使える', color: alert)),
              ),
            ),
          ),
      ]),
      back: true,
    );
  }

  Widget _couponUse(Student s, String id) {
    final c = st.coupons(s).where((x) => x['id'] == id).firstOrNull;
    if (c == null) return _page('クーポン', const SizedBox(), back: true);
    final used = st.couponUsed(sid!, id);
    final expired = asInt(c['until']) < st.now();
    return _page(
      'クーポン',
      ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(border: Border.all(color: alert, width: 2), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Muted('${c['shop']}'),
            const SizedBox(height: 6),
            Text('${c['title']}', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
            Muted('${fmtMd(asInt(c['until']))}まで${'${c['note']}'.isEmpty ? '' : '・${c['note']}'}'),
            const SizedBox(height: 14),
            ValueListenableBuilder<int>(
              valueListenable: st.clock,
              builder: (cc, v, _) {
                final d = jst(st.now());
                return Text('${fmtMd(st.now())} ${fmtHm(st.now())}:${d.second.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600));
              },
            ),
            const Muted('時刻が動いていることを店員が確認します（画面の撮影では使えません）'),
            const SizedBox(height: 14),
            if (used != null) ...[
              const Icon(Icons.check_circle, color: brand, size: 56),
              const Text('使用済み', style: TextStyle(fontWeight: FontWeight.bold)),
              Muted(fmtDt(asInt(used['at']))),
            ] else if (expired)
              const Tag('期限切れです', color: Colors.grey)
            else
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: alert, minimumSize: const Size.fromHeight(48)),
                onPressed: () async {
                  final ok = await confirm(context, 'クーポンを使いますか？', '${c['title']}\n${c['shop']}\n\n店員の前で押してください。使うと元に戻せません。', ok: '使う', danger: true);
                  if (!ok) return;
                  st.useCoupon(sid!, id);
                  if (mounted) toast(context, 'クーポンを使用しました');
                },
                child: const Text('店員の前で「使う」を押す'),
              ),
          ]),
        ),
      ]),
      back: true,
    );
  }

  Widget _surveyBlock(Doc n) {
    final v = st.col('svy')['${n['svyId']}'];
    if (v == null) return const SizedBox();
    final opts = asList(v['opts']).map((e) => '$e').toList();
    final a = st.answer('${v['id']}', sid!);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${v['q']}', style: const TextStyle(fontWeight: FontWeight.bold)),
          if (a != null) ...[
            const SizedBox(height: 8),
            Text('あなたの回答：${opts[asInt(a['opt'])]}'),
            const Muted('ご回答ありがとうございました。'),
          ] else if (asInt(v['until']) < st.now())
            const Muted('回答期間は終了しました')
          else ...[
            for (var i = 0; i < opts.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(svyPick == i ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: svyPick == i ? brand : null),
                title: Text(opts[i]),
                onTap: () => setState(() => svyPick = i),
              ),
            FilledButton(
              onPressed: () {
                if (svyPick == null) {
                  toast(context, '選択肢を1つ選んでください');
                  return;
                }
                st.answerSurvey('${v['id']}', sid!, svyPick!);
                setState(() => svyPick = null);
                toast(context, '回答を送信しました');
              },
              child: const Text('回答する'),
            ),
          ],
        ]),
      ),
    );
  }
}

// ---------- 差別化機能（先回り案内・気持ちチェック・校友モード・保護者共有） ----------
extension _Diff on _StudentAppState {
  /// よく使う機能へのショートカット
  Widget _quickActions() {
    final items = [
      (Icons.calendar_month_rounded, '時間割', const Color(0xFFE3F1EC), brand, () => setState(() => tab = 1)),
      (Icons.local_library_rounded, '図書館', const Color(0xFFE7EEFB), const Color(0xFF2C5AA0), () => setState(() => sub = const _Sub('lib'))),
      (Icons.description_rounded, '証明書', const Color(0xFFF6EFE1), const Color(0xFF8A6116), () => setState(() => sub = const _Sub('cert'))),
      (Icons.confirmation_number_rounded, 'クーポン', const Color(0xFFFDE9E7), const Color(0xFFC2372B), () => setState(() => sub = const _Sub('cpn'))),
    ];
    return Row(children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: items[i].$5,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(children: [
                  IconBadge(items[i].$1, bg: items[i].$3, fg: items[i].$4),
                  const SizedBox(height: 7),
                  Text(items[i].$2, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        ),
      ],
    ]);
  }

  /// 今日のあなたへ：AIが今日気をつけることをまとめて先回りで知らせる
  List<(Color, String, VoidCallback)> _briefItems(Student s) {
    final t = st.now(), out = <(Color, String, VoidCallback)>[];
    final d = jst(t).weekday - 1, dk = dateKey(t);
    void goTab(int i) => setState(() {
          sub = null;
          tab = i;
        });
    void goSub(String k, [String? id]) => setState(() => sub = _Sub(k, id));
    final today = courses.where((c) => c.day == d && isEnrolled(s, c)).toList()..sort((a, b) => a.period - b.period);
    final canc = today.where((c) => st.slotState(c, d).cancelled).toList();
    if (canc.isNotEmpty) out.add((alert, '${canc.map((c) => '${c.period}限「${c.name}」').join('、')}は休講です。空いた時間に図書館の自習席（空き ${20 + fnv(dk) % 30}席）はいかがですか。', () => goSub('lib')));
    if (d < 5) {
      for (final c in today.where((c) => !st.slotState(c, d).cancelled)) {
        final hm = periodTimes[c.period - 1].split(':');
        final start = parseDateKey(dk) + int.parse(hm[0]) * hourMs + int.parse(hm[1]) * minMs;
        if (t < start) {
          final x = st.slotState(c, d);
          out.add((brand, '次の授業は ${c.period}限「${c.name}」（${periodTimes[c.period - 1]}〜・${x.room}${x.moved ? 'に変更' : ''}）です。', () => goTab(1)));
          break;
        }
      }
    }
    for (final a in st.myAssign(s.id)) {
      final due = asInt(a['due']);
      if (!st.submitted(a, s.id) && due > t && due - t < 48 * hourMs) out.add((caution, '「${a['title']}」の締切まであと${dur(due - t)}です。まだ提出されていません。', () => goTab(1)));
    }
    for (final l in st.loans(s.id)) {
      if (l.due - t < 2 * dayMs) out.add((l.due < t ? alert : caution, '「${l.book.title}」の返却期限${l.due < t ? 'を過ぎています' : 'が近づいています（${fmtMd(l.due)}）'}。', () => goSub('lib')));
    }
    for (final c in st.coupons(s)) {
      final u = asInt(c['until']);
      if (st.couponUsed(s.id, '${c['id']}') == null && u > t && u - t < 2 * dayMs) out.add((brand, '「${c['shop']}」のクーポン（${c['title']}）が${fmtMd(u)}で期限切れになります。', () => goSub('cpnUse', '${c['id']}')));
    }
    for (final n in st.myNotices(s.id)) {
      if (n['type'] == 'survey' && st.answer('${n['svyId']}', s.id) == null) out.add((brand, 'アンケート「${'${n['title']}'.replaceAll('【アンケート】', '')}」への回答をお願いします（1分で終わります）。', () => goSub('notice', '${n['id']}')));
    }
    for (final c in courses.where((c) => isEnrolled(s, c))) {
      final r = st.attStat(s, c);
      if (r.n >= 3 && r.a / r.n < .7) out.add((alert, '「${c.name}」の出席率が${(r.a / r.n * 100).round()}%です。このままだと単位の取得に影響するかもしれません。', () => goTab(1)));
    }
    return out.take(5).toList();
  }

  Widget _briefing(Student s) {
    final items = _briefItems(s);
    final h = jst(st.now()).hour;
    final greet = h < 11 ? 'おはようございます' : (h < 17 ? 'こんにちは' : 'こんばんは');
    return Card(
      shape: RoundedRectangleBorder(side: const BorderSide(color: brand), borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [Tag('AI'), Text('今日のあなたへ', style: TextStyle(fontWeight: FontWeight.bold))]),
          const SizedBox(height: 6),
          Text('$greet、${s.name.split(' ').last}さん。${items.isEmpty ? '今日は特に気をつけることはありません。よい一日を！' : '今日気をつけたいことをまとめました。'}'),
          for (final it in items)
            InkWell(
              onTap: it.$3,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 6, right: 8), child: Icon(Icons.circle, size: 8, color: it.$1)),
                  Expanded(child: Text(it.$2, style: const TextStyle(fontSize: 14))),
                  const Icon(Icons.chevron_right, size: 18),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  /// 気持ちチェックイン（週1回）
  Widget _moodCard() {
    final m = st.myMood(sid!);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m == null ? '今週の調子はどうですか？' : '今週の気持ちチェック', style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          if (m == null) ...[
            const Muted('タップするだけで記録できます。回答は学生課の支援にだけ使います。'),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 0; i < moods.length; i++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      st.setMood(sid!, i);
                      toast(context, i >= 3 ? '記録しました。いつでも相談してくださいね' : '記録しました');
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(children: [
                        Icon([Icons.sentiment_very_satisfied, Icons.sentiment_satisfied, Icons.sentiment_neutral, Icons.sentiment_dissatisfied, Icons.sentiment_very_dissatisfied][i], size: 28, color: i >= 3 ? caution : brand),
                        Text(moods[i], style: const TextStyle(fontSize: 10)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ] else ...[
            Text('記録しました：${moods[m]}'),
            if (m >= 3) ...[
              const SizedBox(height: 4),
              const Text('話してくれてありがとうございます。ひとりで抱えこまずに、いつでも相談してくださいね。'),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                FilledButton(
                    onPressed: () => setState(() {
                          chatId = st.moodHelp(sid!);
                          sub = const _Sub('resv');
                        }),
                    child: const Text('学生相談室に予約する')),
                OutlinedButton(onPressed: () => setState(() => tab = 3), child: const Text('AIに話してみる')),
              ]),
            ] else
              const Muted('来週もまた教えてください。'),
          ],
        ]),
      ),
    );
  }

  /// 卒業後の校友モード
  Widget _alumni(Student s) {
    return _page(
      '校友会員証',
      ListView(padding: const EdgeInsets.all(14), children: [
        IdCardShell(
          colors: const [Color(0xFF1E2A44), Color(0xFF2B3A5F), Color(0xFF6B5A2E)],
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('$univName　校友会員証', style: TextStyle(fontSize: 11, color: Colors.white70)),
              const SizedBox(height: 8),
              Text(s.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              Text('校友番号 AL-${s.id.substring(1)}', style: const TextStyle(fontSize: 15, letterSpacing: 1)),
              Text('${s.fac} 2027年3月卒業', style: const TextStyle(fontSize: 12, color: Colors.white70)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  ValueListenableBuilder<int>(valueListenable: st.clock, builder: (c, v, _) => QrImageView(data: st.qrToken(s.id, st.qrWin()), size: 96, backgroundColor: Colors.white, padding: EdgeInsets.zero)),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('卒業後も図書館や施設を利用できます。', style: TextStyle(color: Colors.black87, fontSize: 12))),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        const Card(child: ListTile(title: Text('卒業後も同じアプリで', style: TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('在学中と同じアカウントのまま、証明書の発行・同窓会イベント・キャリア支援を使えます。'))),
        const Text('同窓会・卒業生イベント', style: TextStyle(fontWeight: FontWeight.bold)),
        for (final e in alumniEvents())
          Card(
            child: ListTile(
              title: Text('${e['t']}'),
              subtitle: Text('${fmtMd(asInt(e['d']))}・${e['p']}'),
              trailing: st.joined(s.id, '${e['id']}')
                  ? const Tag('参加予定')
                  : OutlinedButton(
                      onPressed: () {
                        st.joinEvent(s.id, '${e['id']}');
                        toast(context, '参加を申し込みました');
                      },
                      child: const Text('参加する')),
            ),
          ),
        ListTile(title: const Text('卒業証明書・成績証明書の発行'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('cert'))),
      ]),
    );
  }

  /// 保護者との情報共有（本人の同意制）
  Widget _shareCard() {
    final sh = asDoc(st.acct(sid!)['share']);
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('保護者との情報共有', style: TextStyle(fontWeight: FontWeight.bold)),
          const Muted('許可した項目だけを、保護者向けの画面でご家族が確認できます。いつでも変更できます。'),
          for (final e in const [['att', '出席の状況'], ['notice', '大学からの重要連絡と確認状況'], ['fee', '学費の納入状況']])
            SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text(e[1]), value: sh[e[0]] == true, onChanged: (_) => st.toggleShare(sid!, e[0])),
        ]),
      ),
    );
  }
}

/// 「入力中…」の点滅
class _TypingDots extends StatefulWidget {
  const _TypingDots();
  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        builder: (c, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
              decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: ((a.value * 3 - i) % 3) < 1 ? 1 : .3)),
            ),
        ]),
      );
}
