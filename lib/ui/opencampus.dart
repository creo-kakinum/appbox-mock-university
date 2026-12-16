import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/master.dart';
import '../data/store.dart';
import 'common.dart';

/// オープンキャンパスの予約（受験生・保護者はログインせずにゲストで申し込む）
class OcGuestApp extends StatefulWidget {
  const OcGuestApp({super.key, required this.onClose});
  final VoidCallback onClose;
  @override
  State<OcGuestApp> createState() => _OcGuestAppState();
}

class _OcGuestAppState extends State<OcGuestApp> {
  String view = 'home';
  String dk = ocDates.first;
  List<String> sel = [], wait = [];
  String? editing;
  final name = TextEditingController(text: '桜井 未来'), kana = TextEditingController(text: 'さくらい みらい'), school = TextEditingController(text: '都立さくら高等学校（架空）'), email = TextEditingController(text: 'mirai.sakurai@example.com');
  final findId = TextEditingController(), findMail = TextEditingController();
  String grade = '高校3年', how = '電車・バス', fac = '経済学部';
  int comp = 1;
  bool agree = true;

  @override
  void dispose() {
    for (final c in [name, kana, school, email, findId, findMail]) {
      c.dispose();
    }
    super.dispose();
  }

  void go(String v) => setState(() => view = v);
  String lab(String d) => fmtMd(ocDay(d));

  @override
  Widget build(BuildContext context) {
    const titles = {'home': 'オープンキャンパス', 'date': 'プログラムを選ぶ', 'form': '申込者の情報', 'done': '予約が完了しました', 'ticket': '受付票', 'lookup': '予約の確認'};
    return StoreBuilder(builder: (context) {
      return Scaffold(
        appBar: AppBar(
          title: Text(titles[view]!, style: const TextStyle(fontWeight: FontWeight.w800)),
          leading: IconButton(
            icon: Icon(view == 'home' ? Icons.close : Icons.arrow_back),
            tooltip: view == 'home' ? '閉じる' : '戻る',
            onPressed: () => view == 'home' ? widget.onClose() : setState(() {
              view = 'home';
              editing = null;
            }),
          ),
        ),
        body: ListView(padding: const EdgeInsets.all(14), children: switch (view) {
          'date' => _date(),
          'form' => _form(),
          'lookup' => _lookup(),
          'home' => _home(),
          _ => _ticket(view == 'done'),
        }),
      );
    });
  }

  Widget _h(String t) => Padding(padding: const EdgeInsets.fromLTRB(2, 18, 2, 8), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)));

  List<Widget> _home() {
    final r = st.myOc, t = st.now();
    final ns = r == null ? <Doc>[] : st.ocNotes(r);
    return [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF0D5C4B), Color(0xFF14806A)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(20)),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('OPEN CAMPUS 2027', style: TextStyle(color: Colors.white70, fontSize: 12, letterSpacing: 3)),
          SizedBox(height: 6),
          Text('さくら学院大学\nオープンキャンパス', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.3)),
          SizedBox(height: 6),
          Text('模擬授業・キャンパスツアー・学食体験・個別相談。参加無料・事前予約制です。', style: TextStyle(color: Colors.white)),
        ]),
      ),
      if (r != null) ...[
        _h('あなたの予約'),
        Card(
          child: ListTile(
            title: Text('${lab('${r['dk']}')}　${r['id']}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${asList(r['progs']).map((p) => '${ocProg('$p').from} ${ocShort('$p')}').join('／')}${asList(r['wait']).isNotEmpty ? '\nキャンセル待ち ${asList(r['wait']).length}件' : ''}'),
            trailing: FilledButton.tonal(onPressed: () => go('ticket'), child: const Text('受付票')),
            onTap: () => go('ticket'),
          ),
        ),
      ],
      if (ns.isNotEmpty) ...[
        _h('大学からのお知らせ'),
        for (final n in ns.take(3)) Card(child: ListTile(title: Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)), subtitle: Text('${n['by'] ?? '入試広報課'}・${fmtDt(asInt(n['at']))}\n${n['body']}'))),
      ],
      _h('開催日'),
      for (final d in ocDates)
        Builder(builder: (_) {
          final closed = t > ocDue(d);
          final left = ocProgs.fold(0, (a, p) => a + st.ocLeft(d, p.id).clamp(0, 9999)), cap = ocProgs.fold(0, (a, p) => a + st.ocCap(d, p.id));
          final full = ocProgs.where((p) => st.ocLeft(d, p.id) <= 0).length;
          final wd = '日月火水木金土'[jst(ocDay(d)).weekday % 7];
          return Card(
            child: ListTile(
              enabled: !closed,
              leading: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text('${int.parse(d.substring(5, 7))}/${int.parse(d.substring(8))}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), Muted('$wd曜')]),
              title: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Text('10:00〜16:00', style: TextStyle(fontWeight: FontWeight.bold)),
                if (closed) const Tag('受付終了', color: Colors.grey) else if (left / cap < .2) const Tag('残りわずか', color: alert) else const Tag('受付中'),
                if (full > 0) Tag('満席 $full件', color: caution),
              ]),
              subtitle: Text('申込締切 ${fmtDt(ocDue(d))}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                if (st.myOc != null) {
                  toast(context, '予約は1組1回です。日程を変える場合は、いまの予約をキャンセルしてから申し込んでください');
                  return;
                }
                setState(() {
                  dk = d;
                  sel = ['P1'];
                  wait = [];
                  editing = null;
                  view = 'date';
                });
              },
            ),
          );
        }),
      const SizedBox(height: 10),
      Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: () => go('lookup'), child: const Text('予約番号で予約を確認する'))),
      const SizedBox(height: 6),
      const Muted('申し込みにアプリのログインは不要です。予約は保護者の方の同伴も含めて1組ずつ受け付けます。'),
    ];
  }

  List<Widget> _date() {
    final slots = <String, List<String>>{};
    for (final id in sel) {
      (slots[ocProg(id).slot] ??= []).add(id);
    }
    final clash = slots.values.where((a) => a.length > 1).toList();
    final mineNow = editing == null ? <String>[] : asList(st.col('oc')[editing]?['progs']).map((e) => '$e').toList();
    return [
      Card(child: ListTile(title: Text(lab(dk), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), subtitle: Text('10:00〜16:00・申込締切 ${fmtDt(ocDue(dk))}'))),
      const Muted('参加したいプログラムを選んでください（同じ時間帯は1つまで）。満席のプログラムはキャンセル待ちに登録できます。'),
      const SizedBox(height: 8),
      for (final p in ocProgs)
        Builder(builder: (_) {
          final left = st.ocLeft(dk, p.id), cap = st.ocCap(dk, p.id);
          final full = left <= 0 && !mineNow.contains(p.id);
          final on = sel.contains(p.id) || wait.contains(p.id);
          return Card(
            shape: on ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: brand, width: 1.5)) : null,
            child: CheckboxListTile(
              value: on,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (v) => setState(() {
                final l = full ? wait : sel;
                v == true ? l.add(p.id) : l.remove(p.id);
              }),
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${p.from}〜${p.to}　${p.place}', style: const TextStyle(fontSize: 12)),
                Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              subtitle: full
                  ? const Row(children: [Tag('満席', color: alert), Expanded(child: Text('チェックするとキャンセル待ちに登録します', style: TextStyle(fontSize: 12)))])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('残り $left / $cap席', style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: ((cap - left) / cap).clamp(0, 1), minHeight: 5, color: left / cap < .15 ? alert : brand, borderRadius: BorderRadius.circular(99)),
                    ]),
            ),
          );
        }),
      if (clash.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('同じ時間帯のプログラムを2つ選んでいます：${clash.map((a) => a.map(ocShort).join(' と ')).join('、')}', style: const TextStyle(color: alert))),
      const SizedBox(height: 6),
      FilledButton(
        onPressed: (sel.isEmpty && wait.isEmpty) || clash.isNotEmpty
            ? null
            : () {
                if (editing != null) {
                  for (final id in sel) {
                    if (!mineNow.contains(id) && st.ocLeft(dk, id) <= 0) {
                      toast(context, '満席のプログラムがあります。キャンセル待ちに切り替えてください');
                      return;
                    }
                  }
                  st.ocUpdate(editing!, [...sel], [...wait]);
                  setState(() {
                    editing = null;
                    view = 'ticket';
                  });
                  toast(context, '予約内容を変更しました');
                  return;
                }
                go('form');
              },
        child: Text(editing != null ? 'この内容で変更する' : '次へ（申込者の情報）'),
      ),
    ];
  }

  List<Widget> _form() => [
        Muted('${lab(dk)}・${sel.length}プログラム${wait.isNotEmpty ? '・キャンセル待ち ${wait.length}件' : ''}（テスト用の値が入っています）'),
        const SizedBox(height: 10),
        TextField(controller: name, decoration: const InputDecoration(labelText: '氏名')),
        const SizedBox(height: 10),
        TextField(controller: kana, decoration: const InputDecoration(labelText: 'ふりがな')),
        const SizedBox(height: 10),
        TextField(controller: school, decoration: const InputDecoration(labelText: '高校名')),
        const SizedBox(height: 10),
        Pick<String>(label: '学年', value: grade, items: {for (final g in ocGrades) g: g}, onChanged: (v) => setState(() => grade = v)),
        const SizedBox(height: 10),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'メールアドレス（予約の確認に使います）')),
        const SizedBox(height: 10),
        Pick<int>(label: '同伴者（保護者など）', value: comp, items: {for (var i = 0; i <= 3; i++) i: '$i名'}, onChanged: (v) => setState(() => comp = v)),
        const SizedBox(height: 10),
        Pick<String>(label: '来場方法', value: how, items: const {'電車・バス': '電車・バス', '自家用車': '自家用車（駐車場はありません）', '自転車・徒歩': '自転車・徒歩'}, onChanged: (v) => setState(() => how = v)),
        const SizedBox(height: 10),
        Pick<String>(label: '興味のある学部（任意）', value: fac, items: const {'経済学部': '経済学部', '法学部': '法学部', '情報学部': '情報学部', 'まだ決めていない': 'まだ決めていない'}, onChanged: (v) => setState(() => fac = v)),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: agree, onChanged: (v) => setState(() => agree = v ?? false), controlAffinity: ListTileControlAffinity.leading, title: const Text('個人情報は、オープンキャンパスの運営と大学からの入試案内にのみ使うことに同意します。', style: TextStyle(fontSize: 13))),
        FilledButton(
          onPressed: () {
            if (name.text.trim().isEmpty || kana.text.trim().isEmpty) return toast(context, '氏名とふりがなを入力してください');
            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.text.trim())) return toast(context, 'メールアドレスの形式が正しくありません');
            if (!agree) return toast(context, '個人情報の取り扱いへの同意が必要です');
            for (final id in sel) {
              if (st.ocLeft(dk, id) <= 0) return toast(context, '「${ocProg(id).name}」はたった今満席になりました。プログラムを選び直してください');
            }
            st.ocBook(dk, {'name': name.text.trim(), 'kana': kana.text.trim(), 'school': school.text.trim(), 'grade': grade, 'email': email.text.trim(), 'comp': comp, 'how': how, 'fac': fac}, [...sel], [...wait]);
            go('done');
            toast(context, '予約を受け付けました');
          },
          child: const Text('予約する'),
        ),
      ];

  List<Widget> _ticket(bool fresh) {
    final r = st.myOc;
    if (r == null) return [const Muted('予約が見つかりません。')];
    final closed = st.now() > ocDue('${r['dk']}');
    final tok = 'OC27|${r['id']}|${fnv('${r['id']}:oc-secret').toRadixString(36)}';
    final w = asList(r['wait']).map((e) => '$e').toList();
    return [
      if (fresh) Card(color: brand.withValues(alpha: .08), child: ListTile(title: const Text('予約を受け付けました', style: TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('確認メールを ${r['email']} に送りました（モック：メールは送信していません）。当日はこの受付票を正門で見せてください。'))),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(children: [
            const Text('OPEN CAMPUS 2027　受付票', style: TextStyle(fontSize: 12, letterSpacing: 1.5)),
            const SizedBox(height: 4),
            Text('${lab('${r['dk']}')} 10:00〜', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text('${r['id']}', style: const TextStyle(fontSize: 18, letterSpacing: 1.5)),
            const SizedBox(height: 10),
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)), child: QrImageView(data: tok, size: 170, backgroundColor: Colors.white, padding: EdgeInsets.zero)),
            const SizedBox(height: 8),
            Text('${r['name']} さん${asInt(r['comp']) > 0 ? '（同伴 ${r['comp']}名）' : ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            if (r['checkin'] != null) Tag('受付済み ${fmtHm(asInt(r['checkin']))}') else const Muted('受付：9:30〜 正門'),
          ]),
        ),
      ),
      _h('参加するプログラム'),
      for (final id in asList(r['progs']).map((e) => '$e')) Card(child: ListTile(leading: Text('${ocProg(id).from}〜\n${ocProg(id).to}', style: const TextStyle(fontWeight: FontWeight.bold)), title: Text(ocProg(id).name, style: const TextStyle(fontSize: 14)), subtitle: Text(ocProg(id).place))),
      if (w.isNotEmpty) ...[
        _h('キャンセル待ち'),
        for (final id in w) Card(child: ListTile(title: Text(ocProg(id).name), trailing: Tag('${st.ocWaitNo(r, id)}番目', color: caution))),
        const Muted('空きが出たら自動で予約に切り替わり、お知らせが届きます。'),
      ],
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => toast(context, 'カレンダーに「さくら学院大学 オープンキャンパス」を追加しました（モック）'), child: const Text('カレンダーに追加'))),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton(
            onPressed: closed
                ? null
                : () => setState(() {
                      dk = '${r['dk']}';
                      sel = asList(r['progs']).map((e) => '$e').toList();
                      wait = [...w];
                      editing = '${r['id']}';
                      view = 'date';
                    }),
            child: const Text('内容を変更'),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: alert),
        onPressed: closed
            ? null
            : () async {
                if (await confirm(context, '予約をキャンセルしますか？', '${lab('${r['dk']}')}　予約番号 ${r['id']}\nキャンセルした席は、キャンセル待ちの方に順番に回ります。', ok: 'キャンセルする', danger: true)) {
                  st.ocCancel('${r['id']}');
                  go('home');
                  if (mounted) toast(context, '予約をキャンセルしました');
                }
              },
        child: const Text('予約をキャンセル'),
      ),
      if (closed) const Padding(padding: EdgeInsets.only(top: 8), child: Muted('申込締切を過ぎたため、変更・キャンセルは入試広報課（電話 03-0000-0000・架空）へご連絡ください。')),
    ];
  }

  List<Widget> _lookup() {
    final first = st.col('oc').values.firstOrNull;
    if (findId.text.isEmpty && first != null) {
      findId.text = '${first['id']}';
      findMail.text = '${first['email']}';
    }
    return [
      const Muted('予約完了メールに書かれた予約番号と、申し込んだメールアドレスを入力してください。'),
      const SizedBox(height: 10),
      TextField(controller: findId, decoration: const InputDecoration(labelText: '予約番号', hintText: 'OC27-0000')),
      const SizedBox(height: 10),
      TextField(controller: findMail, decoration: const InputDecoration(labelText: 'メールアドレス')),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: () {
          if (!st.ocFind(findId.text.trim(), findMail.text.trim())) return toast(context, '予約番号かメールアドレスが違います');
          go('ticket');
        },
        child: const Text('予約を表示'),
      ),
    ];
  }
}
