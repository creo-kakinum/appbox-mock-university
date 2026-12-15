import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/master.dart';
import '../data/store.dart';
import 'common.dart';

/// 教職員がログインしたときのアプリ。役割（教員・学生課職員・教職員）で使える機能が変わる。
class StaffApp extends StatefulWidget {
  const StaffApp({super.key, required this.id, required this.onLogout});
  final String id;
  final VoidCallback onLogout;
  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _SSub {
  const _SSub(this.kind, [this.id]);
  final String kind;
  final String? id;
}

class _Msg {
  _Msg(this.user, this.text, {this.ref});
  final bool user;
  final String text;
  final String? ref;
  int shown = 0;
}

class _StaffAppState extends State<StaffApp> {
  int tab = 0;
  _SSub? sub;
  String sq = '';
  int? rday;
  String sf1 = '無事', sf2 = 'できる';
  final chat = <_Msg>[];
  String? aiBusy;
  Timer? typer;
  final aiCtl = TextEditingController();
  final searchCtl = TextEditingController();
  final replyCtl = TextEditingController();
  final noteCtl = TextEditingController();

  AppStaff get m => appStaffBy(widget.id)!;
  String get id => widget.id;

  @override
  void dispose() {
    typer?.cancel();
    aiCtl.dispose();
    searchCtl.dispose();
    replyCtl.dispose();
    noteCtl.dispose();
    super.dispose();
  }

  List<(String, IconData, String)> get tabs => switch (m.role) {
        '教員' => [('home', Icons.home_outlined, 'ホーム'), ('cls', Icons.co_present_outlined, '担当授業'), ('oh', Icons.groups_outlined, '学生対応'), ('res', Icons.school_outlined, '研究・学会'), ('nt', Icons.notifications_outlined, 'お知らせ')],
        '学生課職員' => [('home', Icons.home_outlined, 'ホーム'), ('cons', Icons.forum_outlined, '相談対応'), ('stus', Icons.person_search_outlined, '学生'), ('nt', Icons.notifications_outlined, 'お知らせ'), ('mn', Icons.menu, 'メニュー')],
        _ => [('home', Icons.home_outlined, 'ホーム'), ('rsv', Icons.event_available_outlined, '施設予約'), ('bai', Icons.smart_toy_outlined, '業務AI'), ('nt', Icons.notifications_outlined, 'お知らせ'), ('mn', Icons.menu, 'メニュー')],
      };

  void go(String k) => setState(() {
        sub = null;
        tab = tabs.indexWhere((t) => t.$1 == k).clamp(0, 4);
      });
  void open(String kind, [String? x]) => setState(() => sub = _SSub(kind, x));

  Widget _page(String title, Widget body, {bool back = false, List<Widget> actions = const []}) => Scaffold(
        appBar: AppBar(
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          leading: back ? IconButton(icon: const Icon(Icons.arrow_back), tooltip: '戻る', onPressed: () => setState(() => sub = null)) : null,
          automaticallyImplyLeading: false,
          actions: actions,
        ),
        body: body,
      );

  @override
  Widget build(BuildContext context) {
    final unread = st.myNotices(id).where((n) => !st.isRead(n, id)).length;
    final badges = {
      'nt': unread,
      'oh': st.ohList().where((e) => e.value['tid'] == id && e.value['status'] == 'req').length + st.kkAll().where((e) => e.value['tid'] == id && e.value['status'] == 'req').length,
      'cons': m.role == '学生課職員' ? st.consFor(m.dept, waiting: true).length : 0,
    };
    Widget body;
    if (sub != null) {
      body = switch (sub!.kind) {
        'notice' => _noticeDetail(sub!.id!),
        'tcourse' => _tCourse(sub!.id!),
        'scons' => _consult(sub!.id!),
        'sstu' => _student(sub!.id!),
        'menu' => _menu(back: true),
        _ => _page('利用規約・プライバシー', const Padding(padding: EdgeInsets.all(16), child: Text('本アプリは教職員証の提示、学内の連絡、学生対応のために利用します。学生の個人情報は、学生支援の目的に限り閲覧できます。')), back: true),
      };
    } else {
      body = switch (tabs[tab].$1) {
        'home' => _home(),
        'cls' => _classes(),
        'oh' => _oh(),
        'cons' => _consList(),
        'stus' => _stuList(),
        'rsv' => _rsv(),
        'bai' => _bai(),
        'res' => _res(),
        'nt' => _notices(),
        _ => _menu(),
      };
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() {
          tab = i;
          sub = null;
        }),
        destinations: [
          for (final t in tabs)
            NavigationDestination(icon: Badge(isLabelVisible: (badges[t.$1] ?? 0) > 0, label: Text('${badges[t.$1]}'), child: Icon(t.$2)), label: t.$3),
        ],
      ),
    );
  }

  // ---------------- 共通 ----------------
  Widget _staffCard() {
    final c = roleColors[m.role]!;
    return IdCardShell(
      colors: [Color(c[0]), Color(c[1])],
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('$univName　教職員証', style: TextStyle(fontSize: 11, color: Colors.white70)),
          const SizedBox(height: 10),
          Row(children: [
            Container(
              width: 78,
              height: 96,
              decoration: BoxDecoration(color: HSLColor.fromAHSL(1, (fnv(id) % 360).toDouble(), .3, .86).toColor(), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white70, width: 2)),
              child: Icon(Icons.person, size: 64, color: HSLColor.fromAHSL(1, (fnv(id) % 360).toDouble(), .25, .55).toColor()),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('氏名', style: TextStyle(fontSize: 11, color: Colors.white70)),
                Text(m.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const Text('職員番号', style: TextStyle(fontSize: 11, color: Colors.white70)),
                Text(m.no, style: const TextStyle(fontSize: 17, letterSpacing: 1)),
                Text('${m.dept}　${m.title}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.circle, size: 7, color: Color(c[2])), const SizedBox(width: 5), Text(m.role, style: const TextStyle(fontSize: 11))]),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          ValueListenableBuilder<int>(
            valueListenable: st.clock,
            builder: (ctx, v, _) {
              final w = st.qrWin(), left = 60 - (st.now() % 60000) ~/ 1000;
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  QrImageView(data: 'STF1.${m.no}.$w.${fnv('${m.no}:$w:gate-secret').toRadixString(36)}', size: 112, backgroundColor: Colors.white, padding: EdgeInsets.zero),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('入館・図書館・複合機', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                      const Text('60秒ごとに更新。教職員エリアの入館にも使えます。', style: TextStyle(color: Colors.black54, fontSize: 12)),
                      const SizedBox(height: 6),
                      Text('更新まで $left 秒', style: const TextStyle(color: Colors.black87, fontSize: 12)),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: left / 60, minHeight: 4, color: Color(c[0]), backgroundColor: Colors.black12),
                    ]),
                  ),
                ]),
              );
            },
          ),
        ]),
      ),
    );
  }

  Widget _kpis(List<(String, int, String, String?, bool)> items) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 2.1,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (final k in items)
            Card(
              margin: EdgeInsets.zero,
              shape: k.$5 ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: alert, width: 2)) : null,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: k.$4 == null ? null : () => go(k.$4!),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Muted(k.$1),
                    Text.rich(TextSpan(children: [TextSpan(text: '${k.$2}', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: k.$5 ? alert : null)), TextSpan(text: ' ${k.$3}', style: const TextStyle(fontSize: 12))])),
                  ]),
                ),
              ),
            ),
        ],
      );

  Widget _h(String t, [Widget? trailing]) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Row(children: [Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))), if (trailing != null) trailing]),
      );

  Widget _seg(List<String> opts, String cur, ValueChanged<String> on) => SegmentedButton<String>(
        segments: [for (final o in opts) ButtonSegment(value: o, label: Text(o, style: const TextStyle(fontSize: 12)))],
        selected: {cur},
        showSelectedIcon: false,
        onSelectionChanged: (v) => on(v.first),
      );

  Widget _home() {
    final sn = st.myNotices(id).where((n) => n['staff'] == true || n['type'] == 'safety').take(2).toList();
    return _page(
      'ホーム',
      ListView(padding: const EdgeInsets.all(14), children: [
        ..._safety(),
        _staffCard(),
        if (m.role != '教員') _kintai(),
        ...switch (m.role) { '教員' => _tHome(), '学生課職員' => _sHome(), _ => _gHome() },
        _h('学内のお知らせ'),
        if (sn.isEmpty) const Muted('新しいお知らせはありません。'),
        for (final n in sn) _noticeTile(n),
      ]),
      actions: [if (m.role == '教員') TextButton.icon(onPressed: () => open('menu'), icon: const Icon(Icons.menu), label: const Text('メニュー'))],
    );
  }

  List<Widget> _safety() {
    final s = st.safetyNow;
    if (s == null) return [];
    final a = st.safetyAnswer(id);
    if (a != null) {
      return [Card(child: ListTile(leading: const Icon(Icons.verified_user_outlined, color: brand), title: const Text('安否確認：回答済み'), subtitle: Text('${a['st']}・出勤${a['go']}（${fmtDt(asInt(a['at']))}）'))), const SizedBox(height: 8)];
    }
    return [
      Card(
        color: alert.withValues(alpha: .08),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: alert, width: 2)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('安否確認のお願い', style: TextStyle(color: alert, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('${s['title']}'),
            Muted('発信 ${fmtDt(asInt(s['at']))}・3時間以内に回答してください'),
            const SizedBox(height: 10),
            const Muted('あなたの状況'),
            const SizedBox(height: 4),
            _seg(['無事', '軽いけが', '救助が必要'], sf1, (v) => setState(() => sf1 = v)),
            const SizedBox(height: 8),
            const Muted('出勤'),
            const SizedBox(height: 4),
            _seg(['できる', 'できない', '在宅で対応'], sf2, (v) => setState(() => sf2 = v)),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  st.answerSafety(m, sf1, sf2);
                  toast(context, '安否確認に回答しました');
                },
                child: const Text('回答する'),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
    ];
  }

  Widget _kintai() {
    final k = st.kintai(id);
    final dk = dateKey(st.now());
    final days = 8 + fnv('$id${dk.substring(0, 7)}') % 4, ot = (fnv('${id}ot') % 90) / 10;
    Widget t(String l, String key) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Muted(l), Text(k[key] == null ? '--:--' : fmtHm(asInt(k[key])), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))]));
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Expanded(child: Text('今日の出退勤', style: TextStyle(fontWeight: FontWeight.bold))), Muted(fmtMd(st.now()))]),
          const SizedBox(height: 8),
          Row(children: [t('出勤', 'in'), t('退勤', 'out')]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton(
                onPressed: k['in'] != null
                    ? null
                    : () {
                        st.punch(id, 'in');
                        toast(context, '出勤を記録しました（${fmtHm(st.now())}）');
                      },
                child: const Text('出勤'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: k['in'] == null || k['out'] != null
                    ? null
                    : () {
                        st.punch(id, 'out');
                        toast(context, '退勤を記録しました（${fmtHm(st.now())}）。お疲れさまでした');
                      },
                child: const Text('退勤'),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Muted('今月の出勤 $days日・時間外 $ot時間（勤怠システムに自動で連携します）'),
        ]),
      ),
    );
  }

  Widget _noticeTile(Doc n) {
    final r = st.isRead(n, id);
    return Card(
      child: ListTile(
        leading: r ? const SizedBox(width: 8) : const Icon(Icons.circle, size: 9, color: alert),
        title: Text('${n['title']}', style: TextStyle(fontWeight: r ? null : FontWeight.bold)),
        subtitle: Text('${n['by'] ?? ''}・${fmtDt(asInt(n['createdAt']))}'),
        onTap: () => open('notice', '${n['id']}'),
      ),
    );
  }

  Widget _notices() {
    final l = st.myNotices(id);
    return _page('お知らせ', ListView(padding: const EdgeInsets.all(14), children: [if (l.isEmpty) const Muted('お知らせはありません。'), for (final n in l) _noticeTile(n)]));
  }

  Widget _noticeDetail(String nid) {
    final n = st.notice(nid);
    if (n == null) return _page('お知らせ', const Center(child: Text('削除されました')), back: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => st.markRead(n, id));
    return _page(
      'お知らせ',
      ListView(padding: const EdgeInsets.all(16), children: [
        Tag(typeLabel[n['type']] ?? 'お知らせ', color: n['type'] == 'safety' ? alert : null),
        const SizedBox(height: 8),
        Text('${n['title']}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        Muted('${n['by'] ?? ''}・${fmtDt(asInt(n['createdAt']))}'),
        const SizedBox(height: 12),
        Text('${n['body'] ?? ''}', style: const TextStyle(height: 1.7)),
        if (n['type'] == 'safety') ...[const SizedBox(height: 16), FilledButton(onPressed: () => go('home'), child: const Text('ホームで回答する'))],
      ]),
      back: true,
    );
  }

  Widget _menu({bool back = false}) {
    final a = st.acct(id);
    return _page(
      'メニュー',
      ListView(padding: const EdgeInsets.all(14), children: [
        Card(child: ListTile(title: Text('${m.name}（${m.dept}・${m.title}）'), subtitle: Text('役割：${m.role}　ログインした役割に合わせて、使える機能が切り替わっています。'))),
        SwitchListTile(title: const Text('プッシュ通知'), value: a['notif'] == 'granted', onChanged: (v) => st.setNotif(id, v)),
        SwitchListTile(title: const Text('顔認証・指紋で開く'), subtitle: const Text('毎回のログインは不要です'), value: a['bio'] == true, onChanged: (v) => st.put('acct', id, {...st.acct(id), 'bio': v})),
        ListTile(title: const Text('利用規約・プライバシーポリシー'), trailing: const Icon(Icons.chevron_right), onTap: () => open('terms')),
        ListTile(title: const Text('ログアウト'), leading: const Icon(Icons.logout), onTap: widget.onLogout),
        const Padding(padding: EdgeInsets.all(12), child: Muted('アプリ版 1.1.0（モック）')),
      ]),
      back: back,
    );
  }

  // ---------------- 教員 ----------------
  List<Course> get myCourses => [for (final c in m.courses) courseById(c)!];

  List<(Student, Course, ({int a, int n}))> _low() {
    final out = <(Student, Course, ({int a, int n}))>[];
    for (final c in myCourses) {
      for (final s in st.enrolledOf(c)) {
        final r = st.attStat(s, c);
        if (r.n >= 3 && r.a / r.n < .7) out.add((s, c, r));
      }
    }
    return out;
  }

  Color _cc(String cid) => Color((courseColors[cid] ?? [0, 0xFF0D5C4B])[1]);

  List<Widget> _tHome() {
    final t = st.now(), d = jst(t).weekday - 1, dk = dateKey(t);
    final today = myCourses.where((c) => c.day == d).toList()..sort((a, b) => a.period - b.period);
    final low = _low();
    final req = st.ohList().where((e) => e.value['tid'] == id && e.value['status'] == 'req').length;
    final asg = st.notices.where((n) => n['type'] == 'assign' && m.courses.contains(n['courseId']) && asInt(n['due']) > t).length;
    final kk = st.kkAll().where((e) => e.value['tid'] == id && e.value['status'] == 'req').length;
    final nxConf = (conferences.where((c) => c.due > t && !st.presented(id, c.id)).toList()..sort((a, b) => a.due - b.due)).firstOrNull;
    return [
      _h('今日の担当授業'),
      if (today.isEmpty)
        Builder(builder: (_) {
          (Course, int)? nx;
          for (final c in myCourses) {
            for (final x in st.classDates(c, 2)) {
              if (st.startOn(c, x) > t && (nx == null || st.startOn(c, x) < st.startOn(nx.$1, nx.$2))) nx = (c, x);
            }
          }
          return Muted('今日の担当授業はありません。${nx == null ? '' : '次は ${fmtMd(nx.$2)} ${nx.$1.period}限「${nx.$1.name}」です。'}');
        }),
      for (final c in today)
        Builder(builder: (_) {
          final x = st.slotState(c, d), s0 = st.startOn(c, t);
          final live = t >= s0 - 10 * minMs && t < s0 + 90 * minMs;
          final ss = st.enrolledOf(c);
          final k = ss.where((s) => st.liveAtt(s, c, dk)).length;
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => open('tcourse', c.id),
              child: Container(
                decoration: BoxDecoration(border: Border(left: BorderSide(color: _cc(c.id), width: 4))),
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Text('${c.period}限　${c.name}', style: const TextStyle(fontWeight: FontWeight.bold)), if (x.cancelled) const Tag('休講', color: alert)]),
                      Muted('${periodTimes[c.period - 1]}〜・${x.room}${x.moved ? '（変更）' : ''}・履修 ${ss.length}人'),
                      if (live && !x.cancelled) Padding(padding: const EdgeInsets.only(top: 4), child: Tag('授業中・出席 $k/${ss.length}人')),
                    ]),
                  ),
                  FilledButton.tonal(onPressed: () => open('tcourse', c.id), child: Text(live ? '出席を見る' : '出席を取る')),
                ]),
              ),
            ),
          );
        }),
      const SizedBox(height: 12),
      _kpis([('面談の申し込み', req, '件', 'oh', req > 0), ('出席率70%未満', low.length, '人', 'cls', low.isNotEmpty), ('公欠の申請', kk, '件', 'oh', kk > 0), ('受付中の課題', asg, '件', 'cls', false)]),
      if (nxConf != null) ...[
        _h('研究・学会'),
        Card(child: ListTile(title: Text(nxConf.name), subtitle: Text('発表申込の締切 ${fmtDt(nxConf.due)}'), trailing: Tag('あと${dur(nxConf.due - t)}', color: nxConf.due - t < 3 * dayMs ? alert : caution), onTap: () => go('res'))),
      ],
      if (low.isNotEmpty) ...[
        _h('気になる学生（出席率70%未満）'),
        for (final x in low.take(3))
          Card(child: ListTile(title: Text(x.$1.name), subtitle: Text('${x.$2.name}　出席 ${x.$3.a}/${x.$3.n}回（${(x.$3.a * 100 / x.$3.n).round()}%）'), trailing: const Icon(Icons.chevron_right), onTap: () => open('tcourse', x.$2.id))),
      ],
    ];
  }

  Widget _classes() {
    final t = st.now();
    return _page(
      '担当授業',
      ListView(padding: const EdgeInsets.all(14), children: [
        for (final c in myCourses)
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => open('tcourse', c.id),
              child: Container(
                decoration: BoxDecoration(border: Border(left: BorderSide(color: _cc(c.id), width: 4))),
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      Muted('${dayNames[c.day]}曜 ${c.period}限・${c.room}・履修 ${st.enrolledOf(c).length}人・${c.lms}'),
                      Muted('次回 ${(() {
                        final nx = st.classDates(c, 2).where((x) => st.startOn(c, x) + 90 * minMs > t);
                        return nx.isEmpty ? '-' : fmtMd(nx.first);
                      })()}'),
                    ]),
                  ),
                  const Icon(Icons.chevron_right),
                ]),
              ),
            ),
          ),
        const Muted('授業をタップすると、出席コードの表示、出席状況、休講・教室変更の連絡、課題の提出状況を確認できます。'),
      ]),
    );
  }

  Widget _tCourse(String cid) {
    final c = courseById(cid)!, t = st.now(), d = jst(t).weekday - 1, dk = dateKey(t);
    final ss = st.enrolledOf(c), x = st.slotState(c, d), col = _cc(cid);
    final isToday = c.day == d;
    final asg = st.notices.where((n) => n['type'] == 'assign' && n['courseId'] == cid).toList();
    final low = [for (final s in ss) (s, st.attStat(s, c))].where((e) => e.$2.n >= 3 && e.$2.a / e.$2.n < .7).toList();
    final sent = st.notices.where((n) => n['courseId'] == cid && n['byEmail'] == id).take(3).toList();
    Widget att;
    if (isToday && !x.cancelled) {
      final pres = ss.where((s) => st.liveAtt(s, c, dk)).toList(), abs = ss.where((s) => !st.liveAtt(s, c, dk)).toList();
      final s0 = st.startOn(c, t);
      att = Column(children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Muted('今日の出席コード（${c.period}限 ${periodTimes[c.period - 1]}〜）'),
              Text(st.attCode(cid, dk), style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, letterSpacing: 10, color: col)),
              const Muted('教室のスクリーンに表示してください。学生はアプリで入力するか、教室のビーコンで自動的に出席が付きます。'),
            ]),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                const Expanded(child: Text('出席状況（リアルタイム）', style: TextStyle(fontWeight: FontWeight.bold))),
                Text('${pres.length}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Muted(' / ${ss.length}人'),
              ]),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: ss.isEmpty ? 0 : pres.length / ss.length, minHeight: 8, color: col, borderRadius: BorderRadius.circular(99)),
              const SizedBox(height: 8),
              Muted(t < s0 - 5 * minMs ? '授業開始5分前から出席を受け付けます。' : '未出席：${abs.take(8).map((s) => s.name).join('、')}${abs.length > 8 ? ' ほか${abs.length - 8}人' : ''}'),
            ]),
          ),
        ),
      ]);
    } else {
      final nx = st.classDates(c, 3).where((y) => st.startOn(c, y) > t && dateKey(y) != dk);
      att = Card(child: ListTile(title: Text(isToday && x.cancelled ? '今日は休講です' : '次回の授業'), subtitle: Text(nx.isEmpty ? '' : '${fmtMd(nx.first)} ${c.period}限（${periodTimes[c.period - 1]}〜）${c.room}。授業の日に出席コードを表示できます。')));
    }
    return _page(
      c.name,
      ListView(padding: const EdgeInsets.all(14), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(gradient: LinearGradient(colors: [col, col.withValues(alpha: .8)]), borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${dayNames[c.day]}曜 ${c.period}限・${c.lms}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            Text(c.name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            Text('${x.room}　履修者 ${ss.length}人', style: const TextStyle(color: Colors.white)),
          ]),
        ),
        _h('出席'),
        att,
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => _changeDialog(c), child: const Text('休講・教室変更'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: () => _msgDialog(c), child: const Text('履修者に連絡'))),
        ]),
        if (sent.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Muted('送った連絡：${sent.map((n) => '${n['title']}（既読 ${(st.readRate(n) * 100).round()}%）').join('／')}')),
        _h('課題の提出状況'),
        if (asg.isEmpty) const Muted('LMSから取り込んだ課題はありません。'),
        for (final a in asg)
          Builder(builder: (_) {
            final r = st.targets(asDoc(a['target']));
            final sb = r.where((s) => st.submitted(a, s.id)).length, un = r.length - sb;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['title']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Muted('締切 ${fmtDt(asInt(a['due']))}・${a['src'] ?? ''}'),
                  const SizedBox(height: 6),
                  Row(children: [
                    Text('$sb', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    Expanded(child: Muted(' / ${r.length}人 提出')),
                    if (un > 0 && asInt(a['due']) > t)
                      FilledButton.tonal(
                        onPressed: () {
                          final k = st.teacherRemind(m, a);
                          toast(context, '未提出の$k人にリマインドを送りました');
                        },
                        child: Text('未提出の$un人にリマインド'),
                      ),
                  ]),
                ]),
              ),
            );
          }),
        _h('出席率が70%未満の学生', low.isEmpty ? null : Tag('${low.length}人', color: alert)),
        if (low.isEmpty) const Muted('該当する学生はいません。'),
        for (final e in low)
          Card(
            child: ListTile(
              title: Text(e.$1.name),
              subtitle: Text('${e.$1.id}・${e.$1.fac}${e.$1.year}年・出席 ${e.$2.a}/${e.$2.n}回（${(e.$2.a * 100 / e.$2.n).round()}%）'),
              trailing: st.sharedBy(e.$1.id, id)
                  ? const Tag('学生課に共有済み')
                  : TextButton(
                      onPressed: () {
                        st.shareToAffairs(m, e.$1, c);
                        toast(context, '${e.$1.name}さんのことを学生課に共有しました');
                      },
                      child: const Text('学生課に共有'),
                    ),
            ),
          ),
      ]),
      back: true,
    );
  }

  Future<void> _changeDialog(Course c) async {
    var type = 'cancel';
    final dates = st.classDates(c, 4).where((x) => st.startOn(c, x) > st.now() - 60 * minMs).toList();
    var day = dates.isEmpty ? '' : dateKey(dates.first);
    final room = TextEditingController(text: 'B-201'), note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => AlertDialog(
          title: const Text('休講・教室変更の連絡'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${c.name}（${dayNames[c.day]}曜 ${c.period}限）', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              SegmentedButton<String>(segments: const [ButtonSegment(value: 'cancel', label: Text('休講')), ButtonSegment(value: 'room', label: Text('教室変更'))], selected: {type}, showSelectedIcon: false, onSelectionChanged: (v) => ss(() => type = v.first)),
              const SizedBox(height: 10),
              Pick<String>(label: '対象日', value: day, items: {for (final x in dates) dateKey(x): fmtMd(x)}, onChanged: (v) => ss(() => day = v)),
              if (type == 'room') ...[const SizedBox(height: 10), TextField(controller: room, decoration: const InputDecoration(labelText: '変更後の教室'))],
              const SizedBox(height: 10),
              TextField(controller: note, decoration: InputDecoration(labelText: '学生へのひとこと（任意）', hintText: type == 'room' ? 'プロジェクターの不具合のため' : '補講日は決まり次第お知らせします')),
              const SizedBox(height: 8),
              Muted('履修者 ${st.enrolledOf(c).length}人にすぐ通知され、学生の時間割にも反映されます。'),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('連絡する'))],
        ),
      ),
    );
    if (ok != true || !mounted || day.isEmpty) return;
    if (type == 'room' && room.text.trim().isEmpty) {
      toast(context, '変更後の教室を入力してください');
      return;
    }
    final n = st.teacherChange(m, c, type, day, type == 'room' ? room.text.trim() : null, note.text.trim());
    toast(context, '履修者$n人に連絡しました');
  }

  Future<void> _msgDialog(Course c) async {
    final title = TextEditingController(text: '【${c.name}】次回の持ち物'), body = TextEditingController(text: '次回の授業では、電卓とノートパソコンを持参してください。');
    var imp = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => AlertDialog(
          title: const Text('履修者に連絡'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Muted('${c.name}　履修者 ${st.enrolledOf(c).length}人'),
              const SizedBox(height: 10),
              TextField(controller: title, decoration: const InputDecoration(labelText: '件名')),
              const SizedBox(height: 10),
              TextField(controller: body, maxLines: 4, decoration: const InputDecoration(labelText: '本文')),
              CheckboxListTile(contentPadding: EdgeInsets.zero, value: imp, onChanged: (v) => ss(() => imp = v ?? false), title: const Text('重要な連絡として送る（未読の学生に自動で再通知）', style: TextStyle(fontSize: 13))),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('送信する'))],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (title.text.trim().isEmpty || body.text.trim().isEmpty) {
      toast(context, '件名と本文を入力してください');
      return;
    }
    final n = st.teacherMessage(m, c, title.text.trim(), body.text.trim(), imp);
    toast(context, '履修者$n人に送信しました');
  }

  Widget _oh() {
    final l = st.ohList().where((e) => e.value['tid'] == id).toList();
    final req = l.where((e) => e.value['status'] == 'req').toList(), ok = l.where((e) => e.value['status'] == 'ok' && asInt(e.value['at']) > st.now()).toList();
    Widget item(MapEntry<String, Doc> e) {
      final o = e.value, s = st.stu('${o['sid']}');
      final status = '${o['status']}';
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(s?.name ?? '${o['sid']}', style: const TextStyle(fontWeight: FontWeight.bold))), Tag(status == 'req' ? '申し込み' : (status == 'ok' ? '確定' : 'お断り'), color: status == 'req' ? caution : null)]),
            Muted('${s?.fac ?? ''}${s?.year ?? ''}年・${courseById('${o['cid']}')?.name ?? ''}'),
            const SizedBox(height: 6),
            Text('${fmtDt(asInt(o['at']))}〜（20分）', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('${o['text']}'),
            if (status == 'req') ...[
              const SizedBox(height: 8),
              Row(children: [
                FilledButton(
                  onPressed: () {
                    st.ohDecide(m, e.key, true);
                    toast(context, '承認しました。学生に通知しました');
                  },
                  child: const Text('承認する'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () {
                    st.ohDecide(m, e.key, false);
                    toast(context, 'お断りの連絡を送りました');
                  },
                  child: const Text('お断りする'),
                ),
              ]),
            ],
          ]),
        ),
      );
    }

    return _page(
      '学生対応',
      ListView(padding: const EdgeInsets.all(14), children: [
        ..._kkSection(),
        _h('面談・オフィスアワー'),
        Card(child: ListTile(title: const Text('オフィスアワー'), subtitle: Text('毎週水曜 12:10〜12:50・${m.room}\n学生は担当授業の画面から申し込めます。承認すると学生に通知が届きます。'))),
        _h('申し込み', req.isEmpty ? null : Tag('${req.length}件', color: caution)),
        if (req.isEmpty) const Muted('新しい申し込みはありません。'),
        for (final e in req) item(e),
        _h('確定した面談'),
        if (ok.isEmpty) const Muted('予定はありません。'),
        for (final e in ok) item(e),
      ]),
    );
  }

  // ---------------- 学生課職員 ----------------
  List<Widget> _sHome() {
    final w = st.consFor(m.dept, waiting: true), r = st.todayResv(m.dept), wl = st.watchList(), sh = st.unseenShares();
    return [
      const SizedBox(height: 12),
      _kpis([('対応待ちの相談', w.length, '件', 'cons', w.isNotEmpty), ('今日の窓口予約', r.length, '件', null, false), ('見守りが必要な学生', wl.where((x) => x.score >= 40).length, '人', 'stus', false), ('教員からの共有', sh.length, '件', 'stus', sh.isNotEmpty)]),
      _h('今日の窓口予約'),
      if (r.isEmpty) const Muted('今日の予約はありません。AI相談から引き継がれた学生が予約すると、ここに出ます。'),
      for (final x in r)
        Builder(builder: (_) {
          final c = asDoc(st.col('consults')['${x.$2['cid']}']);
          return Card(child: ListTile(leading: Text(fmtHm(x.$1), style: const TextStyle(fontWeight: FontWeight.bold)), title: Text(st.stu('${c['sid']}')?.name ?? ''), subtitle: Text('${c['theme'] ?? ''}・受付 ${c['ticket'] ?? ''}'), trailing: const Icon(Icons.chevron_right), onTap: () => open('scons', '${x.$2['cid']}')));
        }),
      if (sh.isNotEmpty) ...[
        _h('教員からの共有'),
        for (final e in sh) Card(child: ListTile(title: Text('${st.stu('${e.value['sid']}')?.name}　${e.value['byName']}より'), subtitle: Text('${e.value['text']}'), trailing: const Icon(Icons.chevron_right), onTap: () => open('sstu', '${e.value['sid']}'))),
      ],
    ];
  }

  Widget _consList() {
    final all = st.consFor(m.dept);
    all.sort((a, b) {
      final x = a.value['status'] == 'handoff' ? 0 : 1, y = b.value['status'] == 'handoff' ? 0 : 1;
      return x != y ? x - y : asInt(b.value['handoffAt']).compareTo(asInt(a.value['handoffAt']));
    });
    return _page(
      '相談の有人対応',
      ListView(padding: const EdgeInsets.all(14), children: [
        Muted('AI相談で解決しなかった相談が、会話の履歴ごと${m.dept}に引き継がれます。スマホからそのまま回答できます。'),
        const SizedBox(height: 8),
        if (all.isEmpty) const Card(child: ListTile(title: Text('引き継がれた相談はありません'), subtitle: Text('学生アプリのAI相談で「窓口に引き継ぐ」を押すと、ここに届きます（上の帯で学生に切り替えて試せます）。'))),
        for (final e in all)
          Builder(builder: (_) {
            final c = e.value, s = st.stu('${c['sid']}');
            final el = (asInt(c['answeredAt']) > 0 ? asInt(c['answeredAt']) : st.now()) - asInt(c['handoffAt']);
            final open0 = c['status'] == 'handoff';
            return Card(
              child: ListTile(
                title: Row(children: [Text('${c['ticket']}　', style: const TextStyle(fontWeight: FontWeight.bold)), Tag(open0 ? '未対応 ${dur(el)}' : '回答済み', color: open0 ? (el > 2 * hourMs ? alert : caution) : null)]),
                subtitle: Text('${s?.name ?? ''}　${c['theme'] ?? ''}\n${asDoc(asList(c['msgs']).firstOrNull)['text'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('scons', e.key),
              ),
            );
          }),
      ]),
    );
  }

  Widget _consult(String cid) {
    final c = asDoc(st.col('consults')[cid]);
    final s = st.stu('${c['sid']}');
    const tpls = ['窓口でご説明します。来訪予約の時間にお越しください。', '必要書類は学生証と申請書です。申請書は窓口で配布しています。', '状況を確認しました。担当者から改めてご連絡します。'];
    return _page(
      '相談 ${c['ticket'] ?? ''}',
      ListView(padding: const EdgeInsets.all(14), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s?.name ?? '(削除済み)'}  ${c['sid']}', style: const TextStyle(fontWeight: FontWeight.bold)),
              Muted('${s?.fac ?? ''}${s?.year ?? ''}年・${c['theme'] ?? ''}・引き継ぎ ${fmtDt(asInt(c['handoffAt']))}${c['resv'] != null ? '・来訪予約 ${fmtDt(asInt(c['resv']))}' : ''}'),
              const SizedBox(height: 6),
              OutlinedButton(onPressed: () => open('sstu', '${c['sid']}'), child: const Text('この学生の状況を見る')),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        for (final x in asList(c['msgs']).map(asDoc))
          Align(
            alignment: x['role'] == 'u' ? Alignment.centerRight : (x['role'] == 'sys' ? Alignment.center : Alignment.centerLeft),
            child: x['role'] == 'sys'
                ? Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Muted('${x['text']}'))
                : Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 300),
                    decoration: BoxDecoration(
                      color: x['role'] == 'u' ? brand : (x['role'] == 's' ? caution.withValues(alpha: .12) : Theme.of(context).cardColor),
                      borderRadius: BorderRadius.circular(16),
                      border: x['role'] == 's' ? Border.all(color: caution) : null,
                    ),
                    child: Text(x['role'] == 's' ? '${x['dept']}（${x['by'] ?? ''}）\n${x['text']}' : '${x['text']}', style: TextStyle(color: x['role'] == 'u' ? Colors.white : null)),
                  ),
          ),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final t in tpls) ActionChip(label: Text('${t.substring(0, 10)}…'), onPressed: () => setState(() => replyCtl.text = t))]),
        const SizedBox(height: 8),
        TextField(controller: replyCtl, maxLines: 4, decoration: const InputDecoration(hintText: '回答を入力')),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () {
            final t = replyCtl.text.trim();
            if (t.isEmpty) {
              toast(context, '回答を入力してください');
              return;
            }
            st.reply(st.asStaff(m), cid, t);
            replyCtl.clear();
            toast(context, '回答を送りました。学生に通知が届きます');
          },
          child: const Text('回答を送る'),
        ),
      ]),
      back: true,
    );
  }

  Widget _stuRow(Student s, [List<String> tags = const [], bool high = false]) => Card(
        child: ListTile(
          leading: CircleAvatar(backgroundColor: HSLColor.fromAHSL(1, (fnv(s.id) % 360).toDouble(), .3, .86).toColor(), child: Icon(Icons.person, color: HSLColor.fromAHSL(1, (fnv(s.id) % 360).toDouble(), .25, .5).toColor())),
          title: Text('${s.name}  ${s.id}'),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${s.fac}${s.year}年'),
            if (tags.isNotEmpty) Wrap(runSpacing: 4, children: [for (final t in tags.take(2)) Tag(t, color: high ? alert : caution)]),
          ]),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => open('sstu', s.id),
        ),
      );

  Widget _stuList() {
    final q = sq.trim();
    final res = q.isEmpty ? null : st.roster.where((s) => s.id.contains(q.toUpperCase()) || s.name.replaceAll(' ', '').contains(q.replaceAll(' ', ''))).take(20).toList();
    return _page(
      '学生',
      ListView(padding: const EdgeInsets.all(14), children: [
        Row(children: [
          Expanded(child: TextField(controller: searchCtl, decoration: const InputDecoration(hintText: '学籍番号または氏名で検索'), onSubmitted: (v) => setState(() => sq = v))),
          const SizedBox(width: 8),
          FilledButton(onPressed: () => setState(() => sq = searchCtl.text), child: const Text('検索')),
        ]),
        if (res != null) ...[_h('検索結果（${res.length}人）'), if (res.isEmpty) const Muted('見つかりませんでした。'), for (final s in res) _stuRow(s)],
        _h('見守りが必要な学生'),
        const Muted('出席・重要連絡の未読・課題の未提出・気持ちチェック・相談の内容から自動で並べています。'),
        const SizedBox(height: 6),
        for (final x in st.watchList().take(10)) _stuRow(x.s, x.reasons, x.score >= 40),
      ]),
    );
  }

  Widget _student(String sid) {
    final s = st.stu(sid);
    if (s == null) return _page('学生', const SizedBox(), back: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => st.markSharesSeen(sid));
    final rk = st.riskOf(s), ar = st.attRate(s), mv = st.moodOf(sid);
    final cs = st.col('consults').entries.where((e) => e.value['sid'] == sid && e.value['status'] != 'ai').toList();
    final notes = st.notesFor(sid);
    final rc = st.col('riskc')[sid];
    Widget stat(String l, String v, bool warn) => Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Muted(l), Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: warn ? alert : null))]))));
    return _page(
      '学生の状況',
      ListView(padding: const EdgeInsets.all(14), children: [
        _stuRow(s),
        Row(children: [stat('出席率', '${(ar * 100).round()}%', ar < .7), stat('今週の気持ち', mv == null ? '未回答' : moods[mv], mv != null && mv >= 3)]),
        _h('気になる点'),
        if (rk.reasons.isEmpty) const Muted('特にありません。'),
        Wrap(runSpacing: 4, children: [for (final r in rk.reasons) Tag(r, color: rk.score >= 40 ? alert : caution)]),
        _h('相談の履歴'),
        if (cs.isEmpty) const Muted('窓口に引き継がれた相談はありません。'),
        for (final e in cs) Card(child: ListTile(title: Text('${e.value['theme'] ?? ''}'), subtitle: Text('${fmtMd(asInt(e.value['handoffAt']))}・${e.value['status'] == 'handoff' ? '未対応' : '回答済み'}'), trailing: const Icon(Icons.chevron_right), onTap: () => open('scons', e.key))),
        _h('記録・共有'),
        if (notes.isEmpty) const Muted('記録はありません。'),
        for (final e in notes)
          Card(
            child: ListTile(
              title: Row(children: [Tag(e.value['kind'] == 'share' ? '教員から' : '面談記録', color: e.value['kind'] == 'share' ? caution : null), Expanded(child: Muted('${e.value['byName']}・${fmtDt(asInt(e.value['at']))}'))]),
              subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text('${e.value['text']}')),
            ),
          ),
        const SizedBox(height: 8),
        TextField(controller: noteCtl, maxLines: 3, decoration: const InputDecoration(hintText: '面談記録（学内の支援担当者だけが見られます）')),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () {
              if (noteCtl.text.trim().isEmpty) {
                toast(context, '記録の内容を入力してください');
                return;
              }
              st.addNote(m, sid, noteCtl.text.trim());
              noteCtl.clear();
              toast(context, '記録を残しました');
            },
            child: const Text('記録を残す'),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () {
            st.sendInterview(st.asStaff(m), s);
            toast(context, '${s.name}さんに面談の案内を送りました');
          },
          child: Text(rc == null ? '面談の案内を送る' : '面談の案内を再送する'),
        ),
        if (rc != null) Padding(padding: const EdgeInsets.only(top: 6), child: Muted('前回の案内：${fmtDt(asInt(rc['at']))}（${rc['by']}）')),
      ]),
      back: true,
    );
  }

  // ---------------- 教職員（一般の職員） ----------------
  List<Widget> _gHome() {
    final dk = dateKey(st.now());
    final mine = st.col('frsv').entries.where((e) => e.value['by'] == id && e.key.split('_')[1] == dk).toList()..sort((a, b) => a.key.compareTo(b.key));
    return [
      _h('今日の予約'),
      if (mine.isEmpty) const Muted('今日の会議室・公用車の予約はありません。'),
      for (final e in mine)
        Builder(builder: (_) {
          final p = e.key.split('_');
          return Card(child: ListTile(leading: Text('${p[2]}:00', style: const TextStyle(fontWeight: FontWeight.bold)), title: Text(rooms.firstWhere((r) => r[0] == p[0])[1]), subtitle: Text('${e.value['purpose']}')));
        }),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => go('rsv'), child: const Text('会議室を予約'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(onPressed: () => go('bai'), child: const Text('業務AIに聞く'))),
      ]),
    ];
  }

  Widget _rsv() {
    final days = st.roomDays();
    final day = rday != null && days.contains(rday) ? rday! : days.first;
    final isT = dateKey(day) == dateKey(st.now()), hNow = jst(st.now()).hour;
    final cs = Theme.of(context).colorScheme;
    return _page(
      '施設予約',
      ListView(padding: const EdgeInsets.all(14), children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [for (final d in days) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(fmtMd(d)), selected: d == day, onSelected: (_) => setState(() => rday = d)))]),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Row(children: [const SizedBox(width: 64), for (final h in roomHours) Expanded(child: Center(child: Text('$h', style: const TextStyle(fontSize: 11))))]),
              for (final r in rooms)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    SizedBox(width: 64, child: Text(r[1], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                    for (final h in roomHours)
                      Expanded(
                        child: Builder(builder: (_) {
                          final k = st.roomKey(r[0], day, h), b = st.roomBooking(k);
                          final mine = b != null && b['by'] == id, busy = b != null || st.roomBusy(k), past = isT && h < hNow;
                          return Padding(
                            padding: const EdgeInsets.all(1.5),
                            child: Semantics(
                              button: true,
                              label: '${r[1]} $h時 ${mine ? '自分の予約' : (busy ? '予約あり' : (past ? '終了' : '空き'))}',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: past && !mine ? null : () => _slot(r, k, h, day, mine, busy),
                                child: Container(height: 34, decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), color: mine ? brand : (busy ? cs.outlineVariant : (past ? Colors.transparent : brand.withValues(alpha: .14))))),
                              ),
                            ),
                          );
                        }),
                      ),
                  ]),
                ),
              const SizedBox(height: 8),
              const Row(children: [_Legend(Color(0x240D5C4B), '空き'), _Legend(brand, '自分の予約'), _Legend(Color(0xFFCFD8D4), '予約あり')]),
            ]),
          ),
        ),
        _h('施設'),
        for (final r in rooms) Card(child: ListTile(title: Text(r[1]), subtitle: Text(r[2]))),
        const Muted('空いている枠をタップすると1時間単位で予約できます。自分の予約をタップすると取り消せます。'),
      ]),
    );
  }

  Future<void> _slot(List<String> r, String k, int h, int day, bool mine, bool busy) async {
    if (mine) {
      if (await confirm(context, '予約を取り消しますか？', '${r[1]}　${fmtMd(day)} $h:00〜${h + 1}:00\n${st.roomBooking(k)?['purpose']}', ok: '取り消す', danger: true)) {
        st.cancelRoom(k);
        if (mounted) toast(context, '予約を取り消しました');
      }
      return;
    }
    if (busy) {
      toast(context, 'この時間は他の部署が予約しています');
      return;
    }
    final p = TextEditingController(text: r[0] == 'CAR' ? '○○高校への入試広報訪問' : '課内ミーティング');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${r[1]}を予約'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${fmtMd(day)}　$h:00〜${h + 1}:00'), const SizedBox(height: 10), TextField(controller: p, decoration: const InputDecoration(labelText: '利用目的'))]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('予約する'))],
      ),
    );
    if (ok == true && mounted) {
      if (p.text.trim().isEmpty) {
        toast(context, '利用目的を入力してください');
        return;
      }
      st.bookRoom(k, id, p.text.trim());
      toast(context, '予約しました');
    }
  }

  void _ask(String q) {
    q = q.trim();
    if (q.isEmpty || aiBusy != null) return;
    if (st.offline) {
      toast(context, 'オフラインのため送信できません');
      return;
    }
    setState(() {
      chat.add(_Msg(true, q));
      aiBusy = 'think';
    });
    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      final a = st.staffAnswer(q, m.name.split(' ').last);
      final msg = _Msg(false, a.text, ref: a.ref);
      setState(() {
        chat.add(msg);
        aiBusy = 'type';
      });
      typer = Timer.periodic(const Duration(milliseconds: 30), (tm) {
        if (!mounted) return tm.cancel();
        setState(() {
          msg.shown = (msg.shown + 3).clamp(0, msg.text.length);
          if (msg.shown >= msg.text.length) {
            tm.cancel();
            aiBusy = null;
          }
        });
      });
    });
  }

  Widget _bai() {
    final first = m.name.split(' ').last;
    return _page(
      '業務AI',
      Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(14), children: [
            _bubble(false, '$firstさん、こんにちは。休暇・出張・購入・在宅勤務など、教職員の手続きについて学内の規程をもとにご案内します。'),
            if (chat.isEmpty) Wrap(spacing: 6, runSpacing: 6, children: [for (final q in staffKbSuggest) ActionChip(label: Text(q), onPressed: () => _ask(q))]),
            for (final x in chat) _bubble(x.user, x.user ? x.text : x.text.substring(0, x.shown.clamp(0, x.text.length)), ref: !x.user && x.shown >= x.text.length ? x.ref : null),
            if (aiBusy == 'think') const Padding(padding: EdgeInsets.all(8), child: Muted('規程を確認しています…')),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Row(children: [
              Expanded(child: TextField(controller: aiCtl, decoration: const InputDecoration(hintText: '手続きについて質問（個人情報は書かないで）'), onSubmitted: (v) {
                aiCtl.clear();
                _ask(v);
              })),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  final v = aiCtl.text;
                  aiCtl.clear();
                  _ask(v);
                },
                child: const Text('送信'),
              ),
            ]),
          ),
        ),
      ]),
      actions: [if (chat.isNotEmpty) TextButton(onPressed: () => setState(chat.clear), child: const Text('新しい質問'))],
    );
  }

  Widget _bubble(bool user, String text, {String? ref}) => Align(
        alignment: user ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
          constraints: const BoxConstraints(maxWidth: 300),
          decoration: BoxDecoration(color: user ? brand : Theme.of(context).cardColor, borderRadius: BorderRadius.circular(16), border: user ? null : Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: TextStyle(color: user ? Colors.white : null, height: 1.6)),
            if (ref != null) Padding(padding: const EdgeInsets.only(top: 6), child: Muted('根拠：$ref')),
          ]),
        ),
      );
}

extension _Research on _StaffAppState {
  // ---------- 学生の公欠 ----------
  List<Widget> _kkSection() {
    final l = st.kkAll().where((e) => e.value['tid'] == id).toList();
    final req = l.where((e) => e.value['status'] == 'req').toList(), done = l.where((e) => e.value['status'] != 'req').take(3).toList();
    Widget item(MapEntry<String, Doc> e) {
      final k = e.value, s = st.stu('${k['sid']}');
      final status = '${k['status']}';
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(s?.name ?? '', style: const TextStyle(fontWeight: FontWeight.bold))), Tag(status == 'req' ? '申請中' : (status == 'ok' ? '承認' : '却下'), color: status == 'req' ? caution : null)]),
            Muted('${s?.fac ?? ''}${s?.year ?? ''}年・${courseById('${k['cid']}')!.name}　${'${k['dk']}'.substring(5).replaceAll('-', '/')}'),
            const SizedBox(height: 4),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [Tag('${k['reason']}'), Text('${k['detail']}')]),
            Muted('添付：${k['att'] ?? 'なし'}'),
            if (status == 'req') ...[
              const SizedBox(height: 8),
              Row(children: [
                FilledButton(
                  onPressed: () {
                    st.kkDecide(m, e.key, true);
                    toast(context, '承認しました。学生に通知しました');
                  },
                  child: const Text('公欠として承認'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () {
                    st.kkDecide(m, e.key, false);
                    toast(context, '却下を学生に連絡しました');
                  },
                  child: const Text('却下'),
                ),
              ]),
            ],
          ]),
        ),
      );
    }

    return [
      _h('公欠の申請', req.isEmpty ? null : Tag('${req.length}件', color: caution)),
      const Muted('学会発表や課外活動で授業を欠席する学生からの申請です。承認すると出席として扱い、学生に通知します。'),
      const SizedBox(height: 6),
      if (req.isEmpty) const Muted('新しい申請はありません。'),
      for (final e in req) item(e),
      if (done.isNotEmpty) ...[_h('処理済み'), for (final e in done) item(e)],
    ];
  }

  // ---------- 研究・学会 ----------
  Widget _res() {
    final t = st.now();
    final hist = [
      ...fundHist0.where((h) => h.t <= t),
      for (final e in st.tripsOf(id).where((e) => e.value['status'] == 'paid')) (fund: '${e.value['fund']}', t: asInt(e.value['paidAt']), what: '学会出張旅費（${confById('${e.value['cf']}').name}）', amt: st.tripCost(e.value)),
    ]..sort((a, b) => b.t - a.t);
    return _page(
      '研究・学会',
      ListView(padding: const EdgeInsets.all(14), children: [
        _h('研究費'),
        for (final f in funds.keys)
          Builder(builder: (_) {
            final u = st.fundUse(id, f), tot = funds[f]!;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(f, style: const TextStyle(fontWeight: FontWeight.bold))), Muted('2027年度 ${yen(tot)}')]),
                  Text('残り ${yen(u.left)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: SizedBox(
                      height: 9,
                      child: Row(children: [
                        if (u.used > 0) Expanded(flex: u.used, child: Container(color: brand)),
                        if (u.plan > 0) Expanded(flex: u.plan, child: Container(color: caution)),
                        if (u.left > 0) Expanded(flex: u.left, child: Container(color: Theme.of(context).colorScheme.outlineVariant)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Muted('執行済み ${yen(u.used)}・執行予定（出張） ${yen(u.plan)}'),
                ]),
              ),
            );
          }),
        _h('学会の予定と締切'),
        for (final cf in conferences)
          Builder(builder: (_) {
            final pres = st.presented(id, cf.id), left = cf.due - t, cl = st.conflictsOf(m, cf);
            final tr = st.tripsOf(id).where((e) => e.value['cf'] == cf.id).firstOrNull;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(cf.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  Muted('${fmtMd(cf.from)}〜${fmtMd(cf.from + (cf.days - 1) * dayMs)}・${cf.place}・参加費 ${yen(cf.fee)}'),
                  const SizedBox(height: 6),
                  Wrap(runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (pres) const Tag('発表申込済み') else if (left > 0) ...[Text('発表申込の締切 ${fmtDt(cf.due)} '), Tag('あと${dur(left)}', color: left < 3 * dayMs ? alert : caution)] else const Tag('発表申込は締め切りました', color: Colors.grey),
                    if (cl.isNotEmpty) Tag('授業と重なる日あり ${cl.length}コマ', color: caution),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    if (!pres && left > 0)
                      OutlinedButton(
                        onPressed: () {
                          st.markPresented(id, cf.id);
                          toast(context, '発表申込済みにしました');
                        },
                        child: const Text('発表を申し込んだ'),
                      ),
                    if (tr != null && tr.value['status'] != 'back') Tag('出張：${tripStatus[tr.value['status']]}') else ...[if (tr != null) const Tag('差し戻し', color: alert), FilledButton(onPressed: () => _tripDialog(cf), child: Text(tr != null ? '内容を直して再申請' : '出張を申請'))],
                  ]),
                ]),
              ),
            );
          }),
        _h('学会出張'),
        if (st.tripsOf(id).isEmpty) const Muted('申請した出張はありません。上の学会から「出張を申請」できます。'),
        for (final e in st.tripsOf(id))
          Builder(builder: (_) {
            final x = e.value, cf = confById('${x['cf']}'), status = '${x['status']}';
            final end = asInt(x['from']) + (asInt(x['days']) - 1) * dayMs;
            final can = status == 'ok' && t >= end + dayMs - 9 * hourMs;
            final c = asDoc(x['cost']);
            final cx = asList(x['cancelled']).map((v) => asList(v)).toList();
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(cf.name, style: const TextStyle(fontWeight: FontWeight.bold))), Tag(tripStatus[status]!, color: status == 'req' || status == 'settle' ? caution : null)]),
                  Muted('${fmtMd(asInt(x['from']))}〜${fmtMd(end)}・${cf.city}・${x['fund']}'),
                  const SizedBox(height: 4),
                  Text(status == 'paid' || status == 'settle'
                      ? '精算額 ${yen(st.tripCost(x))}${status == 'paid' ? '（${fmtMd(asInt(x['paidAt']))}に振込）' : '（経理で確認中。管理Web（経理担当）で承認されると振込日が決まります）'}'
                      : '見込み ${yen(st.tripCost(x))}（交通費 ${yen(asInt(c['tr']))}・宿泊 ${yen(asInt(c['ht']))}・参加費 ${yen(asInt(c['fee']))}）'),
                  if (cx.isNotEmpty) Muted('休講の連絡：${cx.map((v) => '${'${v[1]}'.substring(5).replaceAll('-', '/')} ${courseById('${v[0]}')!.name}').join('、')}'),
                  if (status == 'req') const Muted('学部長の承認待ちです。管理Web（学部長）で承認されると通知が届きます。'),
                  if (status == 'back') Text('差し戻し理由：${x['backNote']}（上の学会から再申請できます）', style: const TextStyle(color: alert, fontSize: 13)),
                  if (status == 'ok' && x['settleBack'] != null) Text('経理より：${x['settleBack']}', style: const TextStyle(color: alert, fontSize: 13)),
                  if (status == 'ok' && !can) Muted('出張から戻った後（${fmtMd(end + dayMs)}〜）に、領収書を撮影して精算できます。'),
                  if (can) Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton(onPressed: () => _settleDialog(e.key), child: const Text('旅費を精算する'))),
                ]),
              ),
            );
          }),
        _h('研究費の使用履歴'),
        for (final h in hist) Card(child: ListTile(title: Text(h.what, style: const TextStyle(fontSize: 14)), subtitle: Text('${fmtMd(h.t)}・${h.fund}'), trailing: Text(yen(h.amt), style: const TextStyle(fontWeight: FontWeight.bold)))),
      ]),
    );
  }

  Future<void> _tripDialog(Conf cf) async {
    final cl = st.conflictsOf(m, cf);
    final tr = TextEditingController(text: '${fares[cf.city]}'), ht = TextEditingController(text: '${(cf.days - 1) * 12000}'), fee = TextEditingController(text: '${cf.fee}');
    var fund = funds.keys.first;
    var cancel = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => AlertDialog(
          title: const Text('学会出張の申請'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(cf.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              Muted('${fmtMd(cf.from)}〜${fmtMd(cf.from + (cf.days - 1) * dayMs)}・${cf.place}'),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: tr, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '交通費'))),
                const SizedBox(width: 6),
                Expanded(child: TextField(controller: ht, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '宿泊費'))),
                const SizedBox(width: 6),
                Expanded(child: TextField(controller: fee, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '参加費'))),
              ]),
              const SizedBox(height: 10),
              Pick<String>(label: '財源', value: fund, items: {for (final f in funds.keys) f: '$f（残り ${yen(st.fundUse(id, f).left)}）'}, onChanged: (v) => ss(() => fund = v)),
              const SizedBox(height: 10),
              if (cl.isEmpty) const Muted('担当授業と重なる日はありません。')
              else Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: caution.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('授業と重なっています', style: TextStyle(fontWeight: FontWeight.bold)),
                  for (final x in cl) Text('・${x.$2.substring(5).replaceAll('-', '/')} ${x.$1.period}限「${x.$1.name}」'),
                  CheckboxListTile(contentPadding: EdgeInsets.zero, value: cancel, onChanged: (v) => ss(() => cancel = v ?? false), title: const Text('重なる授業を休講にして、履修者にすぐ連絡する', style: TextStyle(fontSize: 13))),
                ]),
              ),
              const SizedBox(height: 6),
              const Muted('申請は学部長に届きます。承認されると通知します。'),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('申請する'))],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    int n(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    final total = n(tr) + n(ht) + n(fee);
    if (total == 0) return toast(context, '費用を入力してください');
    if (st.fundUse(id, fund).left < total) return toast(context, '研究費の残りが足りません。財源を見直してください');
    final k = st.applyTrip(m, cf, n(tr), n(ht), n(fee), fund, cancel && cl.isNotEmpty);
    toast(context, k > 0 ? '出張を申請し、$kコマの休講を履修者に連絡しました' : '出張を申請しました。学部長の承認を待っています');
  }

  Future<void> _settleDialog(String tid) async {
    final x = st.col('trip')[tid]!, cf = confById('${x['cf']}'), c = asDoc(x['cost']);
    final tr = TextEditingController(text: '${c['tr']}'), ht = TextEditingController(text: '${c['ht']}'), fee = TextEditingController(text: '${c['fee']}');
    var scan = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => AlertDialog(
          title: const Text('旅費の精算'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${cf.name}　${x['fund']}', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: brand.withValues(alpha: .07), borderRadius: BorderRadius.circular(12)),
                child: switch (scan) {
                  'busy' => const Column(children: [CircularProgressIndicator(), SizedBox(height: 8), Text('領収書を読み取っています…'), Muted('金額・日付・発行者を確認しています')]),
                  'done' => Column(children: [const Text('領収書3枚を読み取りました', style: TextStyle(fontWeight: FontWeight.bold)), Muted('新幹線 往復・ホテル${cf.days - 1}泊・学会参加費（読み取った金額を下に入れました。違っていたら直してください）')]),
                  _ => Column(children: [
                      FilledButton.icon(
                        onPressed: () {
                          ss(() => scan = 'busy');
                          Future.delayed(const Duration(milliseconds: 1400), () {
                            tr.text = '${asInt(c['tr']) - (fnv(tid) % 7) * 100}';
                            ht.text = '${asInt(c['ht']) > 0 ? asInt(c['ht']) - 1500 : 0}';
                            if (ctx.mounted) ss(() => scan = 'done');
                          });
                        },
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('領収書を撮影する'),
                      ),
                      const SizedBox(height: 6),
                      const Muted('撮影すると金額を自動で読み取ります（モック：撮影は行いません）'),
                    ]),
                },
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: tr, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '交通費'))),
                const SizedBox(width: 6),
                Expanded(child: TextField(controller: ht, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '宿泊費'))),
                const SizedBox(width: 6),
                Expanded(child: TextField(controller: fee, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '参加費'))),
              ]),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: scan == 'done' ? () => Navigator.pop(ctx, true) : null, child: const Text('精算を申請する'))],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    int n(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    st.settleTrip(tid, n(tr), n(ht), n(fee));
    toast(context, '${yen(n(tr) + n(ht) + n(fee))}の精算を申請しました。経理で確認後に振り込みます');
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 4), Text(label, style: const TextStyle(fontSize: 11))]),
      );
}
