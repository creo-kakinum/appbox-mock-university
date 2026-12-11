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
      if (mounted) setState(() => sid = p.getString('stu-sid'));
    });
  }

  @override
  void dispose() {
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
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 84, height: 84, decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(22)), alignment: Alignment.center, child: const Text('さ', style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold))),
            const SizedBox(height: 16),
            Text('$univName\n学生アプリ', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Muted('大学のアカウントでログインします'),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => setState(() => idp = true), child: const Text('大学アカウントでログイン（SSO）')),
            if (Env.isMock) const Padding(padding: EdgeInsets.only(top: 12), child: Muted('モックではテスト用アカウントでログインします')),
          ]),
        ),
      ),
    );
  }

  String idpUser = testStudents.first.id;
  final idpPw = TextEditingController();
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
              idpPw.clear();
            });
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
    final unread = st.myNotices(sid!).where((n) => n['important'] == true && !st.isRead(n, sid!)).toList();
    return _page(
      'デジタル学生証',
      ListView(padding: const EdgeInsets.all(14), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(colors: [Color(0xFF0D5C4B), Color(0xFF123D52)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('$univName　学生証', style: TextStyle(fontSize: 11, color: Colors.white70)),
              const SizedBox(height: 10),
              Row(children: [
                Container(
                  width: 78,
                  height: 96,
                  decoration: BoxDecoration(color: HSLColor.fromAHSL(1, (fnv(s.id) % 360).toDouble(), .3, .86).toColor(), borderRadius: BorderRadius.circular(10)),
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
        Row(children: [const Text('未読の重要連絡', style: TextStyle(fontWeight: FontWeight.bold)), const SizedBox(width: 6), if (unread.isNotEmpty) Tag('${unread.length}件', color: alert)]),
        const SizedBox(height: 6),
        if (unread.isEmpty) const Muted('未読の重要連絡はありません。'),
        ...unread.map(_noticeTile),
        const SizedBox(height: 10),
        const Text('今日の授業', style: TextStyle(fontWeight: FontWeight.bold)),
        ..._today(s),
      ]),
    );
  }

  List<Widget> _today(Student s) {
    final d = jst(st.now()).weekday - 1;
    final cs = courses.where((c) => c.day == d && isEnrolled(s, c)).toList()..sort((a, b) => a.period - b.period);
    if (d > 4 || cs.isEmpty) return [const Muted('今日の授業はありません。')];
    return cs.map((c) {
      final x = st.slotState(c, d);
      return Card(
        child: ListTile(
          leading: Text('${c.period}限\n${periodTimes[c.period - 1]}', textAlign: TextAlign.center),
          title: Row(children: [Flexible(child: Text(c.name)), if (x.cancelled) const Tag('休講', color: alert)]),
          subtitle: Text('${x.moved ? '【教室変更】' : ''}${x.room}　${c.teacher}'),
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

  Widget _aiBox(List<Widget> children, {Color? color, Border? border}) {
    final cs = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8, right: 30),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: color ?? cs.surfaceContainerHighest, border: border, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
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
      return Align(alignment: Alignment.centerRight, child: Container(margin: const EdgeInsets.only(bottom: 8, left: 40), padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(14)), child: Text('${x['text']}', style: TextStyle(color: cs.onPrimary))));
    }
    if (role == 'sys') return Padding(padding: const EdgeInsets.only(bottom: 8), child: Center(child: Muted('${x['text']}')));
    if (role == 's') return _aiBox([Text('${x['dept']}（職員）', style: const TextStyle(fontWeight: FontWeight.bold)), Text('${x['text']}')], color: caution.withValues(alpha: .12), border: Border.all(color: caution));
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
        ListTile(title: const Text('相談履歴・受付状況'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('hist'))),
        ListTile(title: const Text('利用規約・プライバシーポリシー'), trailing: const Icon(Icons.chevron_right), onTap: () => setState(() => sub = const _Sub('terms'))),
        SwitchListTile(
          title: const Text('プッシュ通知'),
          subtitle: Text(a['notif'] == 'granted' ? '許可しています' : '許可していません（アプリ内のお知らせで確認できます）'),
          value: a['notif'] == 'granted',
          onChanged: (v) => v ? _askNotif() : st.setNotif(sid!, false),
        ),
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
