import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/master.dart';
import '../data/store.dart';
import '../env.dart';
import 'common.dart';

/// 教務・学生課向け管理Webアプリ（REQ-UNI-012〜021）
class AdminApp extends StatefulWidget {
  const AdminApp({super.key});
  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  String? email;
  String step = 'login'; // login / mfa / setup / in
  String scr = 'dash';
  String? err;
  final eCtl = TextEditingController(text: 'kyomu@sakura.example'), pCtl = TextEditingController(text: staffPassword), codeCtl = TextEditingController();
  List<String> lastInbox = [];

  static const Map<String, IconData> _icons = {
    'dash': Icons.dashboard_rounded,
    'send': Icons.send_rounded,
    'reads': Icons.done_all_rounded,
    'survey': Icons.assignment_rounded,
    'inbox': Icons.inbox_rounded,
    'risk': Icons.monitor_heart_rounded,
    'kb': Icons.menu_book_rounded,
    'analytics': Icons.insights_rounded,
    'csv': Icons.upload_file_rounded,
    'audit': Icons.list_alt_rounded,
    'users': Icons.group_rounded,
    'trip': Icons.flight_takeoff_rounded,
    'settle': Icons.receipt_long_rounded,
    'kk': Icons.fact_check_rounded,
    'oc': Icons.school_rounded,
  };

  Staff? get me => st.staffBy(email);

  @override
  void initState() {
    super.initState();
    if (mockStaff.value != null) {
      email = mockStaff.value;
      step = 'in';
    }
    mockStaff.addListener(_onMockUser);
  }

  @override
  void dispose() {
    mockStaff.removeListener(_onMockUser);
    super.dispose();
  }

  /// 上の帯でロールが選ばれたら、ログイン手順なしでその職員として入る
  void _onMockUser() {
    final v = mockStaff.value;
    if (v == (step == 'in' ? email : null)) return;
    setState(() {
      email = v;
      step = v == null ? 'login' : 'in';
      err = null;
      scr = 'dash';
      lastInbox = [];
    });
    if (v != null) toast(context, '${st.staffBy(v)?.role}としてログインしました');
  }
  bool can(String k) => me != null && (rolePerms[me!.role] ?? const []).contains(k);
  void refresh() => setState(() {});

  void _id(String id) => WidgetsBinding.instance.addPostFrameCallback((_) => currentScreenId.value = id);

  @override
  Widget build(BuildContext context) {
    return StoreBuilder(builder: (context) {
      if (!st.ready) return const Center(child: CircularProgressIndicator());
      if (me == null || step != 'in') return _loginPage();
      if (scr == 'dash' && !can('dash')) scr = rolePerms[me!.role]!.first;
      _notifyHandoff();
      _id('ADM-${scr.toUpperCase()}');
      final wide = MediaQuery.sizeOf(context).width >= 860;
      final menu = [
        for (final s in adminScreens)
          ListTile(
            dense: true,
            selected: scr == s[0],
            selectedTileColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF173A31) : const Color(0xFFE3F1EC),
            leading: Icon(_icons[s[0]], size: 20),
            title: Text(s[1], style: TextStyle(fontWeight: scr == s[0] ? FontWeight.w700 : FontWeight.w500, color: can(s[0]) ? null : Theme.of(context).colorScheme.onSurfaceVariant)),
            trailing: !can(s[0]) ? const Icon(Icons.lock_outline, size: 15) : (s[0] == 'inbox' && st.inbox(me!, openOnly: true).isNotEmpty ? Tag('${st.inbox(me!, openOnly: true).length}', color: alert) : null),
            onTap: () {
              setState(() => scr = s[0]);
              if (!wide) Navigator.of(context).maybePop();
            },
          ),
      ];
      final who = Card(
        margin: const EdgeInsets.fromLTRB(10, 10, 10, 6),
        child: ListTile(
          leading: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(12)), child: Text(me!.name.substring(0, 1), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
          title: Text(me!.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('${me!.role}・${me!.dept}', style: const TextStyle(fontSize: 12)),
        ),
      );
      final logout = ListTile(dense: true, leading: const Icon(Icons.logout, size: 20), title: const Text('ログアウト'), onTap: _logout);
      final body = can(scr) ? _screen() : _denied();
      if (wide) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 248, child: ListView(padding: const EdgeInsets.symmetric(horizontal: 6), children: [who, const SizedBox(height: 4), ...menu, const Divider(), logout])),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]);
      }
      return Scaffold(
        appBar: AppBar(title: Text(adminScreens.firstWhere((s) => s[0] == scr)[1])),
        drawer: Drawer(child: ListView(padding: const EdgeInsets.symmetric(horizontal: 6), children: [who, ...menu, const Divider(), logout])),
        body: body,
      );
    });
  }

  /// 相談が引き継がれたら担当部署の職員に知らせる（REQ-UNI-018-AC01）
  void _notifyHandoff() {
    if (!can('inbox')) return;
    final ids = st.inbox(me!, openOnly: true).map((e) => e.key).toList();
    final nw = ids.where((i) => !lastInbox.contains(i)).length;
    if (lastInbox.isNotEmpty || ids.isEmpty) {
      if (nw > 0) WidgetsBinding.instance.addPostFrameCallback((_) => toast(context, '新しい相談が引き継がれました（$nw件）：${me!.dept}'));
    }
    lastInbox = ids.isEmpty ? ['-'] : ids;
  }

  void _logout() {
    setState(() {
      email = null;
      step = 'login';
      err = null;
      codeCtl.clear();
      pCtl.text = staffPassword;
    });
    mockStaff.value = null;
  }

  // ---------- ログイン・多要素認証（REQ-UNI-012） ----------
  Widget _loginPage() {
    _id('ADM-LOGIN');
    Widget form;
    if (step == 'mfa' || step == 'setup') {
      form = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (step == 'setup') ...[
          const Text('多要素認証が未設定です。設定が完了するまで業務画面は利用できません。', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Muted('認証アプリで次のキーを登録し、表示された確認コードを入力してください。'),
          SelectableText('MOCK-${fnv(email!).toRadixString(36).toUpperCase()}', style: const TextStyle(fontSize: 18, letterSpacing: 2)),
        ] else
          const Text('認証アプリに表示された6桁の確認コードを入力してください。'),
        const SizedBox(height: 10),
        TextField(controller: codeCtl, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: '確認コード', errorText: err)),
        FilledButton(
          onPressed: () {
            if (!st.mfaOk(email!, codeCtl.text)) {
              setState(() => err = '確認コードが違います');
              return;
            }
            if (step == 'setup') st.setupMfa(email!);
            st.audit(me!.name, 'ログイン', '管理Web', '', '');
            setState(() {
              step = 'in';
              err = null;
              scr = 'dash';
              codeCtl.clear();
            });
            mockStaff.value = email;
          },
          child: Text(step == 'setup' ? '設定して進む' : 'ログイン'),
        ),
        TextButton(onPressed: _logout, child: const Text('やり直す')),
      ]);
    } else {
      form = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in st.staffList)
            ChoiceChip(
              label: Text(s.role),
              selected: eCtl.text.trim() == s.email,
              onSelected: (_) => setState(() {
                eCtl.text = s.email;
                pCtl.text = staffPassword;
                err = null;
              }),
            ),
        ]),
        const SizedBox(height: 12),
        TextField(controller: eCtl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'メールアドレス')),
        const SizedBox(height: 10),
        TextField(controller: pCtl, obscureText: true, decoration: InputDecoration(labelText: 'パスワード', errorText: err, errorMaxLines: 3)),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () {
            final e = eCtl.text.trim().toLowerCase();
            if (e.isEmpty || pCtl.text.isEmpty) {
              setState(() => err = 'メールアドレスとパスワードを入力してください');
              return;
            }
            final m = st.passwordLogin(e, pCtl.text);
            if (m != null) {
              setState(() => err = m);
              return;
            }
            setState(() {
              email = e;
              step = st.staffBy(e)!.mfa ? 'mfa' : 'setup';
              err = null;
              codeCtl.text = st.mfaCode(e); // テスト用に確認コードを入れておく
            });
          },
          child: const Text('次へ'),
        ),
      ]);
    }
    final wideLogin = MediaQuery.sizeOf(context).width >= 760;
    final brandPanel = Container(
      padding: const EdgeInsets.all(32),
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0F6450), brandDeep, navy])),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: GuillochePainter(anchor: const Alignment(1.4, 1.4), opacity: .07))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Container(width: 52, height: 52, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: const Text('さ', style: TextStyle(color: brand, fontSize: 24, fontWeight: FontWeight.bold))),
          const SizedBox(height: 20),
          const Text('管理Webアプリ', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('$univName\n教務課・学生課・教員のための業務画面', style: TextStyle(color: Colors.white70, height: 1.6)),
          const SizedBox(height: 24),
          for (final t in const ['連絡の配信と既読の確認', 'AI相談の引き継ぎ対応', '規程・FAQの管理', 'つまずきの早期把握'])
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [const Icon(Icons.check_circle_rounded, color: Color(0xFF7CF2C6), size: 18), const SizedBox(width: 8), Text(t, style: const TextStyle(color: Colors.white))])),
        ]),
      ]),
    );
    final formPanel = Padding(
      padding: const EdgeInsets.all(28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(step == 'mfa' ? '確認コードの入力' : (step == 'setup' ? '多要素認証の設定' : 'ログイン'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        form,
      ]),
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wideLogin ? 880 : 440),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Card(
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              child: wideLogin ? SizedBox(height: 480, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: brandPanel), Expanded(child: SingleChildScrollView(child: formPanel))])) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [brandPanel, formPanel]),
            ),
            if (Env.isMock) const Muted('テスト用の値が入っています。ロールを選び、「次へ」→「ログイン」で入れます。'),
          ]),
        ),
      ),
    );
  }

  Widget _denied() => ListView(padding: const EdgeInsets.all(20), children: [
        Card(
          shape: RoundedRectangleBorder(side: const BorderSide(color: alert), borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('権限がありません', style: Theme.of(context).textTheme.titleLarge),
              Text('「${adminScreens.firstWhere((s) => s[0] == scr)[1]}」は ${me!.role} のロールでは表示できません。'),
              const Muted('必要な場合はシステム管理者に権限の変更を依頼してください。'),
            ]),
          ),
        ),
      ]);

  Widget _screen() {
    switch (scr) {
      case 'send':
        return _send();
      case 'reads':
        return _reads();
      case 'inbox':
        return _inbox();
      case 'kb':
        return _kb();
      case 'analytics':
        return _analytics();
      case 'csv':
        return _csv();
      case 'audit':
        return _audit();
      case 'users':
        return _users();
      case 'survey':
        return _survey();
      case 'risk':
        return _risk();
      case 'trip':
        return _trips();
      case 'settle':
        return _settles();
      case 'kk':
        return _kkList();
      case 'oc':
        return _ocAdmin();
      default:
        return _dash();
    }
  }

  Widget _pageList(String title, List<Widget> children) => ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 32), children: [
        Row(children: [Expanded(child: Muted('管理Web ／ $title')), ValueListenableBuilder<int>(valueListenable: st.clock, builder: (c, v, _) => Muted('${fmtYmd(st.now())} ${fmtHm(st.now())}'))]),
        const SizedBox(height: 4),
        Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        ...children,
      ]);

  Widget _kpi(String label, String value, String sub) {
    const map = [
      ('既読率', Icons.done_all_rounded, Color(0xFFE3F1EC), brand),
      ('相談', Icons.inbox_rounded, Color(0xFFFFF1DC), caution),
      ('自己解決', Icons.insights_rounded, Color(0xFFE7EEFB), Color(0xFF2C5AA0)),
      ('配信', Icons.send_rounded, Color(0xFFF2E9FB), Color(0xFF6B3FA0)),
      ('要注意', Icons.monitor_heart_rounded, Color(0xFFFDE9E7), Color(0xFFC2372B)),
      ('見守り', Icons.visibility_rounded, Color(0xFFFFF1DC), caution),
      ('面談', Icons.groups_rounded, Color(0xFFE3F1EC), brand),
    ];
    final ic = map.where((m) => label.contains(m.$1)).firstOrNull;
    return SizedBox(
      width: 230,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Muted(label)), if (ic != null) IconBadge(ic.$2, bg: ic.$3, fg: ic.$4, size: 34)]),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, height: 1.1)),
            Muted(sub),
          ]),
        ),
      ),
    );
  }

  // ---------- ダッシュボード ----------
  Widget _dash() {
    final imp = st.notices.where((n) => n['important'] == true).toList();
    final rr = imp.isEmpty ? 0.0 : imp.map(st.readRate).reduce((a, b) => a + b) / imp.length;
    final cs = st.col('consults').values.toList();
    final self = cs.isEmpty ? 0.0 : cs.where((c) => c['status'] == 'ai').length / cs.length;
    final sent = st.notices.where(st.staffSent).toList();
    final wk = sent.where((n) => asInt(n['createdAt']) > st.now() - 7 * dayMs).length;
    return _pageList('ダッシュボード', [
      Wrap(spacing: 10, children: [
        _kpi('重要連絡の既読率', '${(rr * 100).round()}%', '目標 80%以上'),
        _kpi('未対応の相談', '${me!.role == '教員' ? '-' : st.inbox(me!, openOnly: true).length}件', '担当部署あて'),
        _kpi('AI相談の自己解決率', cs.isEmpty ? '—' : '${(self * 100).round()}%', '目標 70%以上・${cs.length}件中'),
        _kpi('今週の配信', '$wk件', '休講・教室変更・お知らせ'),
      ]),
      const SizedBox(height: 12),
      const Text('最近の配信', style: TextStyle(fontWeight: FontWeight.bold)),
      ...sent.take(8).map((n) => Card(
            child: ListTile(
              title: Text('${n['title']}'),
              subtitle: Text('${fmtDt(asInt(n['createdAt']))}${asInt(n['createdAt']) > st.now() ? '（予約）' : ''}・${typeLabel[n['type']]}${n['important'] == true ? '・重要' : ''}・対象${st.recips(n).length}人'),
              trailing: Text('${(st.readRate(n) * 100).round()}%', style: const TextStyle(fontSize: 18)),
            ),
          )),
    ]);
  }

  // ---------- 配信（REQ-UNI-015） ----------
  String sType = 'notice', sImp = '0', sFac = '', sYear = '', sCourse = '';
  final sDate = TextEditingController(), sRoom = TextEditingController(), sTitle = TextEditingController(), sBody = TextEditingController(), sAt = TextEditingController();
  String? sErr;
  Widget _send() {
    final teacher = me!.role == '教員';
    final crs = teacher ? courses.where((c) => me!.courses.contains(c.id)).toList() : courses;
    if (teacher && sCourse.isEmpty && crs.isNotEmpty) sCourse = crs.first.id;
    if (sDate.text.isEmpty) sDate.text = dateKey(st.now());
    Widget f(Widget w) => SizedBox(width: 260, child: Padding(padding: const EdgeInsets.only(bottom: 12), child: w));
    return _pageList('連絡の配信', [
      Wrap(spacing: 12, children: [
        f(Pick<String>(label: '種別', value: sType, items: const {'notice': 'お知らせ', 'cancel': '休講', 'room': '教室変更'}, onChanged: (v) => setState(() => sType = v))),
        f(Pick<String>(label: '重要度', value: sImp, items: const {'0': '通常', '1': '重要（既読確認を求める）'}, onChanged: (v) => setState(() => sImp = v))),
        f(Pick<String>(label: '学部', value: sFac, enabled: !teacher, items: {'': '全学部', for (final x in faculties) x: x}, onChanged: (v) => setState(() => sFac = v))),
        f(Pick<String>(label: '学年', value: sYear, enabled: !teacher, items: const {'': '全学年', '1': '1年', '2': '2年', '3': '3年', '4': '4年'}, onChanged: (v) => setState(() => sYear = v))),
        f(Pick<String>(label: teacher ? '履修科目（担当授業のみ）' : '履修科目', value: sCourse, items: {if (!teacher) '': '指定しない', for (final c in crs) c.id: '${c.id} ${c.name}（${dayNames[c.day]}${c.period}）'}, onChanged: (v) => setState(() => sCourse = v))),
        f(TextField(controller: sDate, decoration: const InputDecoration(labelText: '対象日（休講・教室変更）YYYY-MM-DD'))),
        f(TextField(controller: sRoom, decoration: const InputDecoration(labelText: '変更後の教室（教室変更）'))),
        f(TextField(controller: sAt, decoration: const InputDecoration(labelText: '配信日時（予約）YYYY-MM-DD HH:MM・空欄なら今すぐ'))),
        f(OutlinedButton(
            onPressed: () {
              final t = st.bestTime();
              final j = jst(t);
              setState(() => sAt.text = '${dateKey(t)} ${j.hour.toString().padLeft(2, '0')}:${j.minute.toString().padLeft(2, '0')}');
              toast(context, '既読されやすい ${fmtDt(t)} を配信日時に入れました');
            },
            child: const Text('既読されやすい時刻を選ぶ'))),
      ]),
      Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: _template, child: const Text('種別・科目・日付から定型文を入れる'))),
      const SizedBox(height: 12),
      TextField(controller: sTitle, decoration: const InputDecoration(labelText: '件名（40文字以内）')),
      const SizedBox(height: 12),
      TextField(controller: sBody, maxLines: 4, decoration: InputDecoration(labelText: '本文', errorText: sErr)),
      const SizedBox(height: 12),
      Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: _sendCheck, child: const Text('対象人数を確認する'))),
    ]);
  }

  void _template() {
    final c = courseById(sCourse);
    if (sType == 'notice') {
      if (sTitle.text.isEmpty) sTitle.text = '【お知らせ】';
      return;
    }
    if (c == null) {
      toast(context, '先に履修科目を選んでください');
      return;
    }
    final dt = sDate.text.trim();
    final day = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dt) ? '${int.parse(dt.substring(5, 7))}月${int.parse(dt.substring(8, 10))}日' : '';
    final per = '${c.period}限';
    if (sType == 'cancel') {
      sTitle.text = '【休講】${c.name}（$day$per）';
      sBody.text = '$day$perの「${c.name}」（${c.teacher}）は、担当教員の都合により休講とします。補講日は決まり次第お知らせします。';
    } else {
      final room = sRoom.text.trim().isEmpty ? '（変更後の教室）' : sRoom.text.trim();
      sTitle.text = '【教室変更】${c.name}（$day$per）';
      sBody.text = '$day$perの「${c.name}」の教室を、${c.room}から$roomに変更します。お間違えのないようご注意ください。';
    }
    setState(() {});
  }

  Future<void> _sendCheck() async {
    final title = sTitle.text.trim(), body = sBody.text.trim(), date = sDate.text.trim(), room = sRoom.text.trim();
    String? e;
    if (title.isEmpty) {
      e = '件名を入力してください';
    } else if (title.length > 40) {
      e = '件名は40文字以内で入力してください';
    } else if (body.isEmpty) {
      e = '本文を入力してください';
    } else if (sType != 'notice' && sCourse.isEmpty) {
      e = '休講・教室変更は履修科目を選んでください';
    } else if (sType != 'notice' && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) {
      e = '対象日を YYYY-MM-DD の形で入力してください';
    } else if (sType == 'room' && room.isEmpty) {
      e = '変更後の教室を入力してください';
    }
    var at = 0;
    final atText = sAt.text.trim();
    if (e == null && atText.isNotEmpty) {
      final m = RegExp(r'^(\d{4}-\d{2}-\d{2})[ T](\d{1,2}):(\d{2})$').firstMatch(atText);
      if (m == null) {
        e = '配信日時は YYYY-MM-DD HH:MM の形で入力してください';
      } else {
        at = parseDateKey(m.group(1)!) + int.parse(m.group(2)!) * hourMs + int.parse(m.group(3)!) * minMs;
        if (at <= st.now()) at = 0;
      }
    }
    final tg = me!.role == '教員' ? {'course': sCourse} : {'fac': sFac, 'year': sYear, 'course': sCourse};
    final r = st.targets(tg);
    if (e == null && r.isEmpty) e = '対象の学生が0人です。条件を見直してください';
    setState(() => sErr = e);
    if (e != null) return;
    final ok = await confirm(context, '配信内容の確認', '$title（${typeLabel[sType]}${sImp == '1' ? '・重要' : ''}）\n対象：${[if (sFac.isNotEmpty) sFac, if (sYear.isNotEmpty) '$sYear年', if (sCourse.isNotEmpty) courseById(sCourse)!.name].join('・').ifEmpty('全学生')}\n\n${r.length}人に${at > 0 ? '${fmtDt(at)}に予約配信' : '配信'}します。対象人数はこの時点で確定します。', ok: at > 0 ? '予約する' : '配信する');
    if (!ok) return;
    st.sendNotice(me!, {
      'type': sType,
      'title': title,
      'body': body,
      'important': sImp == '1',
      'target': tg,
      'courseId': sCourse.isEmpty ? null : sCourse,
      'date': sType == 'notice' ? null : date,
      'room': sType == 'room' ? room : null,
      'recipients': r.map((s) => s.id).toList(),
      'at': at,
    });
    sTitle.clear();
    sAt.clear();
    sBody.clear();
    sRoom.clear();
    if (!mounted) return;
    toast(context, at > 0 ? '${fmtDt(at)}に${r.length}人へ予約配信します' : '${r.length}人に配信しました');
    setState(() => scr = can('reads') ? 'reads' : 'dash');
  }

  // ---------- 既読管理（REQ-UNI-016） ----------
  String? sel;
  String vFac = '', vYear = '';
  final vTitle = TextEditingController(text: '学生生活アンケート'), vQ = TextEditingController(text: '学生アプリで一番よく使う機能はどれですか？'), vOpts = TextEditingController(text: '学生証\n時間割・休講の確認\nAI学生相談\nクーポン'), vDays = TextEditingController(text: '7');
  String? vErr;
  Widget _reads() {
    final ns = st.notices.where((n) => st.staffSent(n) && (me!.role != '教員' || n['byEmail'] == me!.email)).toList();
    if (ns.isEmpty) return _pageList('既読管理', [const Muted('配信した連絡がありません。')]);
    final n = ns.firstWhere((x) => x['id'] == sel, orElse: () => ns.first);
    final r = st.recips(n), un = r.where((s) => !st.isRead(n, s)).toList();
    final rd = r.length - un.length;
    return _pageList('既読管理', [
      _escCard(),
      Pick<String>(label: '連絡を選ぶ', value: '${n['id']}', items: {for (final x in ns) '${x['id']}': '${fmtDt(asInt(x['createdAt']))} ${x['important'] == true ? '【重要】' : ''}${x['title']}'}, onChanged: (v) => setState(() => sel = v)),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Row(children: [
              Text('${r.isEmpty ? 0 : (rd / r.length * 100).round()}%', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Expanded(child: LinearProgressIndicator(value: r.isEmpty ? 0 : rd / r.length, minHeight: 10)),
            ]),
            Muted('既読 $rd人 / 対象 ${r.length}人・未読 ${un.length}人'),
            if (n['pushedAt'] != null) Muted('プッシュ送信：登録から${((asInt(n['pushedAt']) - asInt(n['createdAt'])) / 1000).round()}秒で配信基盤へ'),
            if (asList(n['renotify']).isNotEmpty) Muted('再通知の履歴：${asList(n['renotify']).map((x) => '${fmtDt(asInt(asDoc(x)['at']))} ${asList(asDoc(x)['sids']).length}人${asDoc(x)['auto'] == true ? '（自動）' : ''}').join('、')}'),
            if (n['esc48'] != null) Muted('保護者への通知：${fmtDt(asInt(n['esc48']))}（${asInt(n['esc48n'])}人）'),
            if (n['esc72'] != null) Muted('担当職員へ未読者リスト送付：${fmtDt(asInt(n['esc72']))}'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: alert),
                onPressed: un.isEmpty
                    ? null
                    : () {
                        final k = st.renotify(me!, n);
                        toast(context, '未読の$k人にだけ再通知しました');
                      },
                child: Text('未読の${un.length}人に再通知'),
              ),
              OutlinedButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: '学籍番号,氏名\n${un.map((id) => '$id,${st.stu(id)?.name ?? ''}').join('\n')}'));
                  st.audit(me!.name, '出力（未読者CSV）', '${n['title']}', '', '${un.length}件');
                  if (mounted) toast(context, '未読者CSVをコピーしました');
                },
                child: const Text('未読者CSVをコピー'),
              ),
            ]),
          ]),
        ),
      ),
      Text('未読者（${un.length}人）', style: const TextStyle(fontWeight: FontWeight.bold)),
      ...un.take(40).map((id) {
        final s = st.stu(id);
        return ListTile(dense: true, title: Text('$id　${s?.name ?? ''}'), subtitle: Text('${s?.fac ?? ''} ${s?.year ?? ''}年'));
      }),
      if (un.length > 40) Muted('ほか${un.length - 40}人'),
    ]);
  }

  // ---------- 相談の有人対応（REQ-UNI-018） ----------
  String? inboxSel;
  final replyCtl = TextEditingController();
  Widget _inbox() {
    final all = st.inbox(me!);
    final cur = all.where((e) => e.key == inboxSel).firstOrNull ?? all.firstOrNull;
    Widget list = Column(
        children: all.isEmpty
            ? [const Muted('引き継がれた相談はありません。')]
            : all.map((e) {
                final c = e.value;
                final el = (c['answeredAt'] != null ? asInt(c['answeredAt']) : st.now()) - asInt(c['handoffAt']);
                final open = c['status'] == 'handoff';
                final first = asList(c['msgs']).isEmpty ? '' : '${asDoc(asList(c['msgs']).first)['text']}';
                return Card(
                  shape: cur?.key == e.key ? RoundedRectangleBorder(side: BorderSide(color: Theme.of(context).colorScheme.primary), borderRadius: BorderRadius.circular(12)) : null,
                  child: ListTile(
                    onTap: () => setState(() => inboxSel = e.key),
                    title: Row(children: [Text('${c['ticket']} '), open ? Tag('未対応 ${dur(el)}', color: el > 2 * hourMs ? alert : caution) : const Tag('回答済み')]),
                    subtitle: Text('$first\n${c['theme'] ?? ''}・${c['resv'] != null ? '来訪予約 ${fmtDt(asInt(c['resv']))}' : '予約なし'}'),
                  ),
                );
              }).toList());
    Widget detail = const SizedBox();
    if (cur != null) {
      final c = cur.value;
      final s = st.stu('${c['sid']}');
      detail = Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c['ticket']}　${s?.name ?? '(削除済み)'}　${c['sid']}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Muted('${s?.fac ?? ''} ${s?.year ?? ''}年・引き継ぎ ${fmtDt(asInt(c['handoffAt']))}'),
            const Divider(),
            for (final m0 in asList(c['msgs']))
              Builder(builder: (_) {
                final m = asDoc(m0);
                final who = {'u': '学生', 'a': 'AI', 's': '${m['dept']}', 'sys': ''}[m['role']] ?? '';
                final refs = asList(m['refs']).map((k) => st.kbGet('$k')?['rule'] ?? '').where((x) => '$x'.isNotEmpty).join('、');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('${who.isEmpty ? '' : '$who：'}${m['text']}${m['role'] == 'a' ? '\n（根拠：${refs.isEmpty ? 'なし' : refs}${m['human'] == true ? '・有人確認' : ''}）' : ''}'),
                );
              }),
            const SizedBox(height: 8),
            TextField(controller: replyCtl, maxLines: 3, decoration: const InputDecoration(labelText: '回答')),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                if (replyCtl.text.trim().isEmpty) {
                  toast(context, '回答を入力してください');
                  return;
                }
                st.reply(me!, cur.key, replyCtl.text.trim());
                replyCtl.clear();
                toast(context, '回答を送りました');
              },
              child: const Text('回答を送る'),
            ),
            const SizedBox(height: 6),
            Muted('AIに送信した内容（個人情報除去後）：${c['sent'] ?? ''}'),
          ]),
        ),
      );
    }
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return _pageList('相談の有人対応（${me!.dept}）', [
      if (wide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: list), const SizedBox(width: 12), Expanded(flex: 2, child: detail)]) else ...[list, detail],
    ]);
  }

  // ---------- ナレッジ管理（REQ-UNI-017） ----------
  String? kbEdit;
  String kCat = '学生生活', kDept = '学生課';
  final kTitle = TextEditingController(), kRule = TextEditingController(), kBody = TextEditingController(), kKw = TextEditingController(), kPub = TextEditingController();
  String? kErr;
  void _openKb(String key) {
    final k = key == 'new' ? null : st.kbGet(key);
    setState(() {
      kbEdit = key;
      kCat = '${k?['cat'] ?? '学生生活'}';
      kDept = '${k?['dept'] ?? '学生課'}';
      kTitle.text = '${k?['title'] ?? ''}';
      kRule.text = '${k?['rule'] ?? ''}';
      kBody.text = '${k?['body'] ?? ''}';
      kKw.text = '${k?['kw'] ?? ''}';
      kPub.text = dateKey(st.now());
      kErr = null;
    });
  }

  Widget _kb() {
    final all = st.kbAll..sort((a, b) => '${a['id']}'.compareTo('${b['id']}') != 0 ? '${a['id']}'.compareTo('${b['id']}') : asInt(b['ver']) - asInt(a['ver']));
    final live = st.kbLive.map((k) => '${k['id']}__v${k['ver']}').toSet();
    return _pageList('ナレッジ管理（規程・FAQ）', [
      const Muted('AIは公開日を過ぎた最新版だけを回答に使います。'),
      const SizedBox(height: 8),
      if (kbEdit != null)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kbEdit == 'new' ? '新規登録' : '${st.kbGet(kbEdit!)?['id']} の改訂', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 12, children: [
                SizedBox(width: 200, child: Pick<String>(label: '分類', value: kCat, items: const {'履修': '履修', '授業': '授業', '試験': '試験', '学費': '学費', '奨学金': '奨学金', '学生生活': '学生生活', '証明書': '証明書', 'IT': 'IT'}, onChanged: (v) => setState(() => kCat = v))),
                SizedBox(width: 200, child: Pick<String>(label: '担当部署', value: kDept, items: const {'教務課': '教務課', '学生課': '学生課'}, onChanged: (v) => setState(() => kDept = v))),
                SizedBox(width: 200, child: TextField(controller: kPub, decoration: const InputDecoration(labelText: '公開日 YYYY-MM-DD'))),
              ]),
              const SizedBox(height: 12),
              TextField(controller: kTitle, decoration: const InputDecoration(labelText: '件名')),
              const SizedBox(height: 12),
              TextField(controller: kRule, decoration: const InputDecoration(labelText: '根拠（規程名・条項）')),
              const SizedBox(height: 12),
              TextField(controller: kBody, maxLines: 4, decoration: const InputDecoration(labelText: '本文')),
              const SizedBox(height: 12),
              TextField(controller: kKw, decoration: InputDecoration(labelText: '検索キーワード（空白区切り）', errorText: kErr)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                FilledButton(
                  onPressed: () {
                    if (kTitle.text.trim().isEmpty || kBody.text.trim().isEmpty || kRule.text.trim().isEmpty) {
              setState(() => kErr = '件名・根拠・本文を入力してください');
              return;
            }
                    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(kPub.text.trim())) {
              setState(() => kErr = '公開日を YYYY-MM-DD の形で入力してください');
              return;
            }
                    st.kbSave(me!, kbEdit == 'new' ? null : kbEdit, {
                      'cat': kCat,
                      'dept': kDept,
                      'year': 2027,
                      'rule': kRule.text.trim(),
                      'title': kTitle.text.trim(),
                      'body': kBody.text.trim(),
                      'kw': kKw.text.trim().isEmpty ? kTitle.text.trim() : kKw.text.trim(),
                      'pub': parseDateKey(kPub.text.trim()),
                    });
                    toast(context, '保存しました（公開日 ${kPub.text.trim()}）');
                    setState(() => kbEdit = null);
                  },
                  child: const Text('保存する'),
                ),
                OutlinedButton(onPressed: () => setState(() => kbEdit = null), child: const Text('キャンセル')),
              ]),
            ]),
          ),
        )
      else
        Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: () => _openKb('new'), child: const Text('規程・FAQを追加'))),
      const SizedBox(height: 8),
      ...all.map((k) {
        final key = '${k['id']}__v${k['ver']}';
        final p = asInt(k['pub']);
        final status = live.contains(key) ? const Tag('AI参照中') : (p > st.now() ? const Tag('公開予定', color: caution) : const Tag('旧版', color: Colors.grey));
        return Card(
          child: ListTile(
            title: Row(children: [Flexible(child: Text('${k['id']} 第${k['ver']}版　${k['title']}')), const SizedBox(width: 6), status]),
            subtitle: Text('${k['rule']}・${k['year'] ?? 2027}年度・公開日 ${fmtYmd(p)}'),
            trailing: TextButton(onPressed: () => _openKb(key), child: const Text('改訂')),
          ),
        );
      }),
    ]);
  }

  // ---------- 質問傾向の分析（REQ-UNI-019） ----------
  Widget _analytics() {
    const themes = ['履修', '学費', '授業', '学生生活', '奨学金', 'その他'];
    const hist = [
      [42, 18, 12, 9, 6, 8],
      [55, 21, 10, 11, 7, 6],
      [38, 15, 14, 8, 9, 7],
      [61, 24, 9, 12, 5, 9],
    ];
    const hSelf = [.66, .63, .71, .68];
    final ws = st.weekStart();
    final cs = st.col('consults').values.where((c) => asInt(c['createdAt']) >= ws).toList();
    final cur = themes.map((t) => cs.where((c) => t == 'その他' ? !themes.sublist(0, 5).contains(c['theme']) : c['theme'] == t).length).toList();
    final rows = <List<dynamic>>[
      for (var i = 0; i < 4; i++) ['${fmtMd(ws - (4 - i) * 7 * dayMs)}週', hist[i], hSelf[i]],
      ['${fmtMd(ws)}週（今週）', cur, cs.isEmpty ? null : cs.where((c) => c['status'] == 'ai').length / cs.length],
    ];
    final top = <String, int>{};
    for (final c in st.col('consults').values) {
      final m = asList(c['msgs']);
      if (m.isNotEmpty) top['${asDoc(m.first)['text']}'] = (top['${asDoc(m.first)['text']}'] ?? 0) + 1;
    }
    final topL = top.entries.toList()..sort((a, b) => b.value - a.value);
    return _pageList('質問傾向の分析', [
      const Muted('過去4週は表示確認用の模擬データ、今週はモックで実際に行われた相談の集計です。'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(columns: [const DataColumn(label: Text('週')), for (final t in themes) DataColumn(label: Text(t), numeric: true), const DataColumn(label: Text('自己解決率'), numeric: true)], rows: [
          for (final r in rows)
            DataRow(cells: [
              DataCell(Text('${r[0]}')),
              for (final v in (r[1] as List)) DataCell(Text('$v')),
              DataCell(Text(r[2] == null ? '—' : '${((r[2] as double) * 100).round()}%')),
            ]),
        ]),
      ),
      const SizedBox(height: 12),
      const Text('根拠が見つからなかった質問（FAQ追加の候補）', style: TextStyle(fontWeight: FontWeight.bold)),
      if (st.unansweredQuestions().isEmpty) const Muted('ありません。'),
      ...st.unansweredQuestions().take(10).map((q) => ListTile(
            dense: true,
            title: Text(q),
            trailing: can('kb')
                ? TextButton(
                    onPressed: () {
                      _openKb('new');
                      kTitle.text = q;
                      kKw.text = q;
                      setState(() => scr = 'kb');
                    },
                    child: const Text('FAQに追加'))
                : null,
          )),
      const SizedBox(height: 12),
      const Text('よくある質問', style: TextStyle(fontWeight: FontWeight.bold)),
      if (topL.isEmpty) const Muted('まだ相談がありません。'),
      ...topL.take(8).map((e) => ListTile(dense: true, title: Text(e.key), trailing: Text('${e.value}件'))),
    ]);
  }

  // ---------- 学務データ取り込み（REQ-UNI-021） ----------
  final csvCtl = TextEditingController();
  CsvCheck? csv;
  Widget _csv() {
    final r = csv;
    return _pageList('学務データ取り込み（CSV）', [
      const Muted('学生・履修をCSVで取り込みます。形式を検証し、差分（追加・変更・削除）を確認してから反映します。'),
      const SizedBox(height: 8),
      TextField(controller: csvCtl, maxLines: 8, style: const TextStyle(fontFamily: 'monospace', fontSize: 13), decoration: const InputDecoration(labelText: 'CSVを貼り付け', hintText: '学籍番号,氏名,学部,学年,履修科目')),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        OutlinedButton(onPressed: () => setState(() => csvCtl.text = sampleCsv), child: const Text('サンプルCSVを入れる')),
        FilledButton(onPressed: () => setState(() => csv = st.checkCsv(csvCtl.text)), child: const Text('検証して差分を確認')),
      ]),
      const SizedBox(height: 12),
      if (r != null && r.errors.isNotEmpty) Section('形式エラー（${r.errors.length}件）。反映できません。', r.errors.map((e) => Text('・$e', style: const TextStyle(color: alert))).toList()),
      if (r != null && r.errors.isEmpty)
        Section('差分　追加 ${r.add.length}・変更 ${r.chg.length}・削除 ${r.del.length}', [
          ...r.add.map((s) => Text('追加　${s.id} ${s.name} ${s.fac}${s.year}年')),
          ...r.chg.map((c) => Text('変更　${c[1].id}　${c[0].fac}${c[0].year}年 ${c[0].enr!.join(';')} → ${c[1].fac}${c[1].year}年 ${c[1].enr!.join(';')}', style: const TextStyle(color: caution))),
          ...r.del.map((s) => Text('削除　${s.id} ${s.name}', style: const TextStyle(color: alert))),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: r.add.length + r.chg.length + r.del.length == 0
                ? null
                : () {
                    st.applyCsv(me!, r);
                    setState(() => csv = null);
                    toast(context, '差分を反映しました');
                  },
            child: const Text('この差分を反映する'),
          ),
        ]),
    ]);
  }

  // ---------- 操作ログ（REQ-UNI-014） ----------
  Widget _audit() {
    final l = st.col('audit').values.toList()..sort((a, b) => asInt(b['at']).compareTo(asInt(a['at'])));
    return _pageList('操作ログ', [
      Muted('データの登録・変更・削除・出力を記録します（${l.length}件）。'),
      ...l.take(200).map((x) => ListTile(
            dense: true,
            title: Text('${x['action']}　${x['target']}'),
            subtitle: Text('${fmtDt(asInt(x['at']))}・${x['who']}${'${x['before']}${x['after']}'.isEmpty ? '' : '\n変更前：${x['before']}\n変更後：${x['after']}'}'),
          )),
    ]);
  }

  // ---------- 利用者・権限・連携（REQ-UNI-013） ----------
  Widget _users() {
    return _pageList('利用者・権限・連携', [
      ...st.staffList.map((s) {
        final l = st.col('lock')[st.lockKey(s.email)];
        final locked = l != null && asInt(l['until']) > st.now();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(width: 220, child: Text('${s.name}\n${s.email}')),
              SizedBox(width: 200, child: Pick<String>(label: 'ロール', value: s.role, items: {for (final r in rolePerms.keys) r: r}, onChanged: (v) => st.changeRole(me!, s.email, v))),
              s.mfa ? const Tag('多要素認証 設定済み') : const Tag('多要素認証 未設定', color: caution),
              if (locked) Tag('ロック中 〜${fmtHm(asInt(l!['until']))}', color: alert),
              if (locked) TextButton(onPressed: () => st.unlock(me!, s.email), child: const Text('解除')),
            ]),
          ),
        );
      }),
      const SizedBox(height: 12),
      const Text('連携設定（アダプタ）', style: TextStyle(fontWeight: FontWeight.bold)),
      ...[
        ['IF-01 LMS', 'LMSスタブ（シナリオ操作パネル）', 'Moodle Webサービス／Google Classroom API'],
        ['IF-02 学務', 'CSV取り込み（サンプルCSV）', '学務システムのCSV'],
        ['IF-03 SSO', 'テスト用アカウント（模擬SSO）', '学内認証基盤（SAML／OIDC）'],
        ['IF-04 LLM', '模擬応答（規程・FAQから回答を組み立てる）', '本番契約のLLM API'],
        ['通知', '画面上の通知表示（模擬）', 'APPBOX プッシュ配信'],
        ['データ保存', 'この端末内（模擬）', '本番サーバー'],
      ].map((r) => ListTile(dense: true, title: Text(r[0]), subtitle: Text('現在：${r[1]}\n本番：${r[2]}'))),
      const Muted('画面とロジックは共通のまま、データの取得先（アダプタ）の差し替えで本番に移行します（REQ-UNI-028）。'),
    ]);
  }
}

// ---------- 追加機能（アンケート・つまずきの早期把握） ----------
extension _AdminMore on _AdminAppState {
  Widget _survey() {
    final vs = st.col('svy').values.toList()..sort((a, b) => asInt(b['createdAt']).compareTo(asInt(a['createdAt'])));
    return _pageList('アンケート', [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('新しいアンケート', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 12, children: [
              SizedBox(width: 200, child: Pick<String>(label: '学部', value: vFac, items: {'': '全学部', for (final x in faculties) x: x}, onChanged: (v) => setState(() => vFac = v))),
              SizedBox(width: 200, child: Pick<String>(label: '学年', value: vYear, items: const {'': '全学年', '1': '1年', '2': '2年', '3': '3年', '4': '4年'}, onChanged: (v) => setState(() => vYear = v))),
              SizedBox(width: 200, child: TextField(controller: vDays, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '回答期限（日後）'))),
            ]),
            const SizedBox(height: 12),
            TextField(controller: vTitle, decoration: const InputDecoration(labelText: '件名')),
            const SizedBox(height: 12),
            TextField(controller: vQ, decoration: const InputDecoration(labelText: '質問')),
            const SizedBox(height: 12),
            TextField(controller: vOpts, maxLines: 4, decoration: InputDecoration(labelText: '選択肢（1行に1つ）', errorText: vErr)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                final opts = vOpts.text.split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
                final days = int.tryParse(vDays.text) ?? 0;
                String? e;
                if (vTitle.text.trim().isEmpty || vQ.text.trim().isEmpty) {
                  e = '件名と質問を入力してください';
                } else if (opts.length < 2) {
                  e = '選択肢を2つ以上入力してください';
                } else if (days <= 0) {
                  e = '回答期限を入力してください';
                }
                if (e != null) {
                  setState(() => vErr = e);
                  return;
                }
                final n = st.createSurvey(me!, vTitle.text.trim(), vQ.text.trim(), opts, days, vFac, vYear);
                setState(() => vErr = n == 0 ? '対象の学生が0人です' : null);
                if (n > 0) toast(context, '$n人にアンケートを配信しました');
              },
              child: const Text('配信する'),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      const Text('結果', style: TextStyle(fontWeight: FontWeight.bold)),
      if (vs.isEmpty) const Muted('まだアンケートはありません。'),
      for (final v in vs)
        Builder(builder: (_) {
          final n = st.col('notices')['${v['nid']}'];
          final r = n == null ? <String>[] : st.recips(n);
          final opts = asList(v['opts']).map((e) => '$e').toList();
          final ans = st.col('ans').values.where((a) => a['vid'] == v['id']).toList();
          final cnt = [for (var i = 0; i < opts.length; i++) ans.where((a) => asInt(a['opt']) == i).length];
          final mx = cnt.fold<int>(1, (m, x) => x > m ? x : m);
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${v['title']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Muted('${fmtDt(asInt(v['createdAt']))}配信・期限 ${fmtMd(asInt(v['until']))}'),
                const SizedBox(height: 6),
                Text('${v['q']}'),
                Muted('回答 ${ans.length} / 対象 ${r.length}人（回答率 ${r.isEmpty ? 0 : (ans.length / r.length * 100).round()}%）'),
                const SizedBox(height: 8),
                for (var i = 0; i < opts.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      SizedBox(width: 150, child: Text(opts[i], overflow: TextOverflow.ellipsis)),
                      Expanded(child: LinearProgressIndicator(value: cnt[i] / mx, minHeight: 10, borderRadius: BorderRadius.circular(99))),
                      SizedBox(width: 40, child: Text('${cnt[i]}', textAlign: TextAlign.right)),
                    ]),
                  ),
              ]),
            ),
          );
        }),
    ]);
  }

  Widget _risk() {
    final list = st.roster.where((s) => st.alive(s.id)).map((s) => (s: s, r: st.riskOf(s))).where((x) => x.r.score >= 20).toList()..sort((a, b) => b.r.score - a.r.score);
    final top = list.take(30).toList();
    return _pageList('つまずきの早期把握', [
      const Muted('出席・重要連絡の未読・課題の未提出・相談の内容から、支援が必要そうな学生を一覧にします（第2期で計画している退学予兆の検知の表示確認用。判定は模擬の規則です）。'),
      const SizedBox(height: 8),
      Wrap(spacing: 10, children: [
        _kpi('要注意の学生', '${list.where((x) => x.r.score >= 40).length}人', 'スコア40以上'),
        _kpi('見守り', '${list.where((x) => x.r.score < 40).length}人', 'スコア20〜39'),
        _kpi('面談を案内済み', '${st.col('riskc').length}人', 'このモックでの操作'),
      ]),
      if (top.isEmpty) const Muted('該当する学生はいません。'),
      for (final x in top)
        Card(
          child: ListTile(
            leading: CircleAvatar(backgroundColor: (x.r.score >= 40 ? alert : caution).withValues(alpha: .15), child: Text('${x.r.score}', style: TextStyle(color: x.r.score >= 40 ? alert : caution, fontWeight: FontWeight.bold))),
            title: Text('${x.s.name}　${x.s.id}'),
            subtitle: Text('${x.s.fac} ${x.s.year}年\n${x.r.reasons.join('／')}'),
            isThreeLine: true,
            trailing: st.col('riskc')[x.s.id] != null
                ? Muted('案内済み ${fmtMd(asInt(st.col('riskc')[x.s.id]!['at']))}')
                : OutlinedButton(
                    onPressed: () {
                      st.sendInterview(me!, x.s);
                      toast(context, '${x.s.name}さんに面談の案内を送りました');
                    },
                    child: const Text('面談を案内')),
          ),
        ),
    ]);
  }
}

extension _AdminEsc on _AdminAppState {
  /// 届くまで追いかける（重要連絡の自動フォロー）の設定
  Widget _escCard() {
    final cfg = st.escCfg;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('届くまで追いかける（重要連絡の自動フォロー）', style: TextStyle(fontWeight: FontWeight.bold)),
          const Muted('重要連絡が未読のままのとき、時間の経過に合わせて自動で手を打ちます。'),
          for (final e in const [['on24', '24時間後', '未読の学生だけに自動で再通知'], ['on48', '48時間後', '情報共有に同意している学生の保護者に知らせる'], ['on72', '72時間後', '担当職員に未読者リストを送る']])
            SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text('${e[1]}　${e[2]}'), value: cfg[e[0]]!, onChanged: (_) => st.toggleEsc(me!, e[0])),
        ]),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String d) => isEmpty ? d : this;
}

// ---------- 学会出張の承認（学部長）／旅費精算・研究費（経理）／公欠の状況（教務） ----------
extension _Research on _AdminAppState {
  String _who(String tid) {
    final a = appStaffBy(tid);
    return a == null ? tid : '${a.name} ${a.title}';
  }

  Widget _trips() {
    final l = st.tripsAll();
    final req = l.where((e) => e.value['status'] == 'req').length;
    return _pageList('学会出張の承認', [
      const Muted('教員がアプリから申請した学会出張です。授業との重なり・休講の連絡・研究費の残りを確認して承認します。承認すると教員のアプリに通知が届きます。'),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [_kpi('承認待ち', '$req件', ''), _kpi('今年度の承認済み', '${l.where((e) => !['req', 'back'].contains(e.value['status'])).length}件', '')]),
      const SizedBox(height: 12),
      if (l.isEmpty) const Card(child: ListTile(title: Text('申請はまだありません'), subtitle: Text('表示を「スマホアプリ」にして教員（山本先生）でログインし、「研究・学会」から出張を申請すると、ここに届きます。'))),
      for (final e in l)
        Builder(builder: (_) {
          final x = e.value, cf = confById('${x['cf']}'), status = '${x['status']}', c = asDoc(x['cost']);
          final tch = appStaffBy('${x['tid']}');
          final u = st.fundUse('${x['tid']}', '${x['fund']}');
          final cl = tch == null ? <(Course, String)>[] : st.conflictsOf(tch, cf);
          final cx = asList(x['cancelled']).map((v) => asList(v)).toList();
          return Card(
            shape: status == 'req' ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: caution)) : null,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text('${_who('${x['tid']}')}　${cf.name}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))), Tag(tripStatus[status]!, color: status == 'req' ? caution : (status == 'back' ? alert : null))]),
                Muted('申請 ${fmtDt(asInt(x['at']))}・${fmtMd(cf.from)}〜${fmtMd(cf.from + (cf.days - 1) * dayMs)}・${cf.place}'),
                const SizedBox(height: 10),
                Wrap(spacing: 32, runSpacing: 12, children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Muted('費用の見込み'), Text(yen(asInt(c['tr']) + asInt(c['ht']) + asInt(c['fee'])), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), Muted('交通費 ${yen(asInt(c['tr']))}・宿泊 ${yen(asInt(c['ht']))}・参加費 ${yen(asInt(c['fee']))}')]),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Muted('財源：${x['fund']}'), Text('残り ${yen(u.left)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), Muted('この出張を含む執行予定 ${yen(u.plan)}')]),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Muted('担当授業との重なり'),
                    if (cl.isEmpty) const Text('なし'),
                    for (final y in cl)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('${y.$2.substring(5).replaceAll('-', '/')} ${y.$1.period}限 ${y.$1.name} '),
                        cx.any((v) => v[0] == y.$1.id && v[1] == y.$2) ? const Tag('休講連絡済み') : const Tag('休講の連絡なし', color: alert),
                      ]),
                  ]),
                ]),
                if (status == 'back') Padding(padding: const EdgeInsets.only(top: 8), child: Muted('差し戻し理由：${x['backNote']}')),
                if (x['okBy'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Muted('承認：${x['okBy']}（${fmtDt(asInt(x['okAt']))}）')),
                if (status == 'req' && can('trip')) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    FilledButton(
                      onPressed: () {
                        st.approveTrip(me!, e.key);
                        toast(context, '承認しました。教員に通知しました');
                      },
                      child: const Text('承認する'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(onPressed: () => _tripBack(e.key), child: const Text('差し戻す')),
                  ]),
                ],
              ]),
            ),
          );
        }),
    ]);
  }

  Future<void> _tripBack(String id) async {
    final t = TextEditingController(text: '宿泊費の根拠（宿泊先の見積）を添えて再申請してください。');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('差し戻し'),
        content: TextField(controller: t, maxLines: 3, decoration: const InputDecoration(labelText: '差し戻す理由（教員に届きます）')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('差し戻す'))],
      ),
    );
    if (ok != true || !mounted) return;
    if (t.text.trim().isEmpty) return toast(context, '理由を入力してください');
    st.returnTrip(me!, id, t.text.trim());
    toast(context, '差し戻しました。教員に通知しました');
  }

  Widget _settles() {
    final l = st.tripsAll().where((e) => ['settle', 'paid'].contains(e.value['status'])).toList();
    final waiting = l.where((e) => e.value['status'] == 'settle').length;
    Widget rcpt(String n, int v) => v == 0
        ? const SizedBox()
        : Container(
            width: 104,
            height: 128,
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: const Color(0xFFFBFBF7), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.black12), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))]),
            child: DefaultTextStyle(
              style: const TextStyle(fontSize: 10, color: Color(0xFF333333)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('領収書', style: TextStyle(fontWeight: FontWeight.bold)), Text(n), const Divider(height: 8), Text(yen(v), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)), const Spacer(), const Text('読み取り済み', style: TextStyle(color: Colors.black45))]),
            ),
          );
    return _pageList('旅費精算・研究費', [
      const Muted('教員が領収書を撮影して申請した旅費精算です。読み取った金額と見込み額の差を確認して承認すると、振込日が決まり、研究費から執行されます。'),
      const SizedBox(height: 12),
      Text('精算の確認${waiting > 0 ? '（$waiting件）' : ''}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      const SizedBox(height: 8),
      if (l.isEmpty) const Muted('精算の申請はまだありません。'),
      for (final e in l)
        Builder(builder: (_) {
          final x = e.value, cf = confById('${x['cf']}'), s = asDoc(x['settle']), c = asDoc(x['cost']);
          final est = asInt(c['tr']) + asInt(c['ht']) + asInt(c['fee']), total = asInt(s['total']), diff = total - est;
          final paid = x['status'] == 'paid';
          return Card(
            shape: paid ? null : RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: caution)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text('${_who('${x['tid']}')}　${cf.name}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))), Tag(paid ? '振込済み・執行済み' : '確認待ち', color: paid ? null : caution)]),
                Muted('精算の申請 ${fmtDt(asInt(x['settleAt']))}・財源 ${x['fund']}'),
                const SizedBox(height: 10),
                Wrap(spacing: 16, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.start, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [rcpt('新幹線 往復', asInt(s['tr'])), rcpt('ホテル', asInt(s['ht'])), rcpt('学会参加費', asInt(s['fee']))]),
                  SizedBox(
                    width: 280,
                    child: Column(children: [
                      ListTile(dense: true, title: const Text('見込み（申請時）'), trailing: Text(yen(est))),
                      ListTile(dense: true, title: const Text('精算額（領収書）'), trailing: Text(yen(total), style: const TextStyle(fontWeight: FontWeight.bold))),
                      ListTile(dense: true, title: const Text('差額'), trailing: Text('${diff > 0 ? '+' : (diff < 0 ? '-' : '')}${yen(diff.abs())}', style: TextStyle(color: diff > 0 ? alert : brand))),
                    ]),
                  ),
                ]),
                if (paid) Muted('振込日 ${fmtMd(asInt(x['paidAt']))}・承認 ${x['paidBy'] ?? ''}'),
                if (!paid && can('settle'))
                  Row(children: [
                    FilledButton(
                      onPressed: () {
                        final pay = st.approveSettle(me!, e.key);
                        toast(context, '承認しました。振込日 ${fmtMd(pay)}');
                      },
                      child: const Text('精算を承認して振込日を確定'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () {
                        st.returnSettle(me!, e.key);
                        toast(context, '差し戻しました');
                      },
                      child: const Text('差し戻す'),
                    ),
                  ]),
              ]),
            ),
          );
        }),
      const SizedBox(height: 16),
      const Text('研究費の執行状況（2027年度）', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      const SizedBox(height: 8),
      Card(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(columns: const [DataColumn(label: Text('教員')), DataColumn(label: Text('財源')), DataColumn(label: Text('予算'), numeric: true), DataColumn(label: Text('執行済み'), numeric: true), DataColumn(label: Text('執行予定'), numeric: true), DataColumn(label: Text('残り'), numeric: true)], rows: [
            for (final a in appStaff.where((a) => a.role == '教員'))
              for (final f in funds.keys)
                DataRow(cells: [
                  DataCell(Text('${a.name} ${a.title}')),
                  DataCell(Text(f)),
                  DataCell(Text(yen(funds[f]!))),
                  DataCell(Text(yen(st.fundUse(a.id, f).used))),
                  DataCell(Text(yen(st.fundUse(a.id, f).plan))),
                  DataCell(Text(yen(st.fundUse(a.id, f).left), style: const TextStyle(fontWeight: FontWeight.bold))),
                ]),
          ]),
        ),
      ),
    ]);
  }

  Widget _kkList() {
    final l = st.kkAll();
    int cnt(String s) => l.where((e) => e.value['status'] == s).length;
    return _pageList('公欠の申請状況', [
      const Muted('学生がアプリから申請し、授業の担当教員が承認・却下した公欠の一覧です。承認されたものは出席として扱われています。'),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [_kpi('教員の確認待ち', '${cnt('req')}件', ''), _kpi('承認（出席扱い）', '${cnt('ok')}件', ''), _kpi('却下', '${cnt('ng')}件', '')]),
      const SizedBox(height: 12),
      Card(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(dataRowMaxHeight: 72, columns: const [DataColumn(label: Text('申請日')), DataColumn(label: Text('学生')), DataColumn(label: Text('授業・欠席日')), DataColumn(label: Text('理由・内容')), DataColumn(label: Text('担当教員')), DataColumn(label: Text('状態'))], rows: [
            for (final e in l)
              DataRow(cells: [
                      DataCell(Text(fmtMd(asInt(e.value['at'])))),
                      DataCell(Text('${st.stu('${e.value['sid']}')?.name ?? ''}\n${e.value['sid']}')),
                      DataCell(Text('${courseById('${e.value['cid']}')!.name}\n${'${e.value['dk']}'.substring(5).replaceAll('-', '/')}')),
                      DataCell(SizedBox(width: 320, child: Text('【${e.value['reason']}】${e.value['detail']}\n添付：${e.value['att'] ?? ''}'))),
                      DataCell(Text(appStaffBy('${e.value['tid']}')?.name ?? '')),
                      DataCell(Tag(e.value['status'] == 'req' ? '確認待ち' : (e.value['status'] == 'ok' ? '承認' : '却下'), color: e.value['status'] == 'req' ? caution : null)),
                    ]),
          ]),
        ),
      ),
    ]);
  }
}

// ---------- オープンキャンパス（入試広報課） ----------
String? _ocDay;
String _ocQ = '';
final _ocSearch = TextEditingController();

extension _OpenCampus on _AdminAppState {
  Widget _ocAdmin() {
    final dk = _ocDay != null && ocDates.contains(_ocDay) ? _ocDay! : (ocDates.where((d) => ocDay(d) + dayMs > st.now()).firstOrNull ?? ocDates.first);
    final all = st.ocAll().where((r) => r['dk'] == dk).toList();
    final ok = all.where((r) => r['status'] == 'ok').toList();
    final q = _ocQ.toUpperCase();
    final shown = (q.isEmpty ? (ok.toList()..sort((a, b) => asInt(b['at']).compareTo(asInt(a['at'])))) : ok.where((r) => '${r['id']}'.contains(q) || '${r['name']}'.replaceAll(' ', '').contains(q.replaceAll(' ', '')))).take(30).toList();
    final waitN = st.col('oc').values.where((r) => r['dk'] == dk && r['status'] != 'cancel').fold(0, (a, r) => a + asList(r['wait']).length);
    return _pageList('オープンキャンパス', [
      const Muted('受験生・保護者がアプリから予約した内容です（ログイン不要のゲスト申込）。定員の調整、当日の受付、参加者への一斉連絡ができます。'),
      const SizedBox(height: 12),
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final d in ocDates)
          ChoiceChip(
            label: Text(fmtMd(ocDay(d))),
            selected: d == dk,
            onSelected: (_) {
              _ocDay = d;
              refresh();
            },
          ),
        Muted('　申込締切 ${fmtDt(ocDue(dk))}'),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _kpi('申込', '${ok.length}組', 'キャンセル ${all.length - ok.length}組'),
        _kpi('来場予定', '${ok.fold(0, (a, r) => a + 1 + asInt(r['comp']))}人', '本人＋同伴者'),
        _kpi('当日受付済み', '${ok.where((r) => r['checkin'] != null).length}組', ''),
        _kpi('キャンセル待ち', '$waitN件', '空きが出ると自動で繰り上げ'),
      ]),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('プログラム別の申込状況', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(columns: const [DataColumn(label: Text('時間')), DataColumn(label: Text('プログラム')), DataColumn(label: Text('会場')), DataColumn(label: Text('定員'), numeric: true), DataColumn(label: Text('申込'), numeric: true), DataColumn(label: Text('残り'), numeric: true), DataColumn(label: Text('受付済み'), numeric: true), DataColumn(label: Text(''))], rows: [
                for (final p in ocProgs)
                  DataRow(cells: [
                    DataCell(Text('${p.from}〜${p.to}')),
                    DataCell(Text(p.name)),
                    DataCell(Text(p.place)),
                    DataCell(Text('${st.ocCap(dk, p.id)}')),
                    DataCell(Text('${st.ocCount(dk, p.id)}')),
                    DataCell(st.ocLeft(dk, p.id) <= 0 ? const Tag('満席', color: alert) : Text('${st.ocLeft(dk, p.id)}')),
                    DataCell(Text('${ok.where((r) => r['checkin'] != null && asList(r['progs']).contains(p.id)).length}')),
                    DataCell(OutlinedButton(
                      onPressed: () {
                        st.ocRaiseCap(me!, dk, p.id);
                        toast(context, '定員を10席増やしました。キャンセル待ちの方を繰り上げました');
                      },
                      child: const Text('定員+10'),
                    )),
                  ]),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 12, runSpacing: 12, children: [
        SizedBox(
          width: 420,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('当日の受付', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const Muted('正門で受付票のQRを読み取るか、予約番号を入力します。'),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(onPressed: () => toast(context, st.ocScan(dk)), icon: const Icon(Icons.qr_code_scanner), label: const Text('QRを読み取る（モック）')),
                  OutlinedButton(onPressed: _ocInDialog, child: const Text('予約番号で受付')),
                ]),
              ]),
            ),
          ),
        ),
        SizedBox(
          width: 420,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('参加者への一斉連絡', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Muted('${fmtMd(ocDay(dk))}に予約している${ok.length}組に、アプリのお知らせで届きます。'),
                const SizedBox(height: 10),
                FilledButton(onPressed: () => _ocMsgDialog(dk), child: const Text('連絡を作成して送信')),
              ]),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Text('申込者一覧', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _ocSearch,
                  decoration: const InputDecoration(hintText: '予約番号・氏名で検索', isDense: true),
                  onSubmitted: (v) {
                    _ocQ = v.trim();
                    refresh();
                  },
                ),
              ),
              OutlinedButton(
                onPressed: () {
                  _ocQ = _ocSearch.text.trim();
                  refresh();
                },
                child: const Text('検索'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: st.ocCsv(me!, dk)));
                  if (mounted) toast(context, '申込者一覧（${all.length}件）をCSV形式でコピーしました。表計算ソフトに貼り付けられます');
                },
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('CSVをコピー'),
              ),
            ]),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(dataRowMaxHeight: 96, columns: const [DataColumn(label: Text('予約番号')), DataColumn(label: Text('氏名')), DataColumn(label: Text('高校・学年')), DataColumn(label: Text('同伴'), numeric: true), DataColumn(label: Text('プログラム')), DataColumn(label: Text('受付'))], rows: [
                for (final r in shown)
                  DataRow(cells: [
                    DataCell(Text('${r['id']}${r['seed'] == true ? '' : '（アプリ）'}')),
                    DataCell(Text('${r['name']}')),
                    DataCell(Text('${r['school']}\n${r['grade']}')),
                    DataCell(Text('${r['comp']}')),
                    DataCell(Text([...asList(r['progs']).map((p) => ocShort('$p')), if (asList(r['wait']).isNotEmpty) 'キャンセル待ち ${asList(r['wait']).length}件'].join('\n'), style: const TextStyle(fontSize: 12))),
                    DataCell(r['checkin'] != null
                        ? Tag('受付済み ${fmtHm(asInt(r['checkin']))}')
                        : OutlinedButton(onPressed: () => toast(context, st.ocCheckin('${r['id']}')), child: const Text('受付'))),
                  ]),
              ]),
            ),
            Muted(q.isNotEmpty ? '検索結果 ${shown.length}件' : '新しい順に30件を表示（全${ok.length}組）'),
          ]),
        ),
      ),
    ]);
  }

  Future<void> _ocInDialog() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('予約番号で受付'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: '予約番号', hintText: '例：OC27-1101')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('受付'))],
      ),
    );
    if (ok == true && mounted) toast(context, st.ocCheckin(c.text.trim().toUpperCase()));
  }

  Future<void> _ocMsgDialog(String dk) async {
    final t = TextEditingController(text: '【${fmtMd(ocDay(dk))}】当日の持ち物と集合場所'), b = TextEditingController(text: '受付は9:30から正門で行います。受付票（QR）と筆記用具をお持ちください。学食体験に参加する方は500円をご用意ください。');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('参加者への一斉連絡'),
        content: SizedBox(width: 460, child: Column(mainAxisSize: MainAxisSize.min, children: [TextField(controller: t, decoration: const InputDecoration(labelText: '件名')), const SizedBox(height: 10), TextField(controller: b, maxLines: 4, decoration: const InputDecoration(labelText: '本文'))])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('送信'))],
      ),
    );
    if (ok != true || !mounted) return;
    if (t.text.trim().isEmpty || b.text.trim().isEmpty) return toast(context, '件名と本文を入力してください');
    final n = st.ocMessage(me!, dk, t.text.trim(), b.text.trim());
    toast(context, '${fmtMd(ocDay(dk))}の参加者 $n組に送信しました');
  }
}
