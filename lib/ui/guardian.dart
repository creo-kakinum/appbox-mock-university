import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/master.dart';
import '../data/store.dart';
import 'common.dart';

/// 保護者ビュー：学生本人が許可した項目だけを家族が確認できる
class GuardianView extends StatefulWidget {
  const GuardianView({super.key});
  @override
  State<GuardianView> createState() => _GuardianViewState();
}

class _GuardianViewState extends State<GuardianView> {
  String sid = testStudents[1].id;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final v = p.getString('guard-sid');
      if (v != null && mounted) setState(() => sid = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return StoreBuilder(builder: (context) {
      final s = st.stu(sid);
      final a = st.acct(sid);
      final sh = asDoc(a['share']);
      final children = <Widget>[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: const LinearGradient(colors: [Color(0xFF123D52), Color(0xFF0D5C4B)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('$univName　保護者向け', style: TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 4),
            Text('${guardians[sid] ?? '保護者'} さま', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: sid,
                  items: [for (final t in testStudents) DropdownMenuItem(value: t.id, child: Text('ご家族：${t.name}'))],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => sid = v);
                    final p = await SharedPreferences.getInstance();
                    await p.setString('guard-sid', v);
                  },
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
      ];
      if (s == null || !st.alive(sid)) {
        children.add(const Muted('このアカウントは利用できません。'));
      } else if (sh.values.every((v) => v != true)) {
        children.add(Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s.name}さんが情報の共有を許可していません', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Muted('大学生本人の同意がある場合だけ、出席や大学からの重要連絡をお知らせします。共有はご本人が学生アプリの「メニュー → 保護者との情報共有」から設定できます。'),
            ]),
          ),
        ));
      } else {
        children.add(Muted('${s.name}さんが共有を許可した項目だけを表示しています（許可日 ${fmtMd(asInt(a['shareAt']))}）。'));
        final gn = st.col('gnote').values.where((g) => g['sid'] == sid).toList()..sort((x, y) => asInt(y['at']).compareTo(asInt(x['at'])));
        if (gn.isNotEmpty) {
          children.add(Card(
            shape: RoundedRectangleBorder(side: const BorderSide(color: alert), borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('大学からのお知らせ', style: TextStyle(fontWeight: FontWeight.bold)),
                for (final g in gn.take(4)) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${g['text']}\n${fmtDt(asInt(g['at']))}')),
              ]),
            ),
          ));
        }
        if (sh['att'] == true) {
          children.add(Section('出席の状況', [
            for (final c in courses.where((c) => isEnrolled(s, c)))
              Builder(builder: (_) {
                final r = st.attStat(s, c);
                final p = r.n == 0 ? 1.0 : r.a / r.n;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [Expanded(child: Text(c.name)), Text('${(p * 100).round()}%', style: TextStyle(color: p < .7 ? alert : null, fontWeight: p < .7 ? FontWeight.bold : null))]),
                );
              }),
          ]));
        }
        if (sh['notice'] == true) {
          final imp = st.notices.where((n) => n['important'] == true && asInt(n['createdAt']) <= st.now() && st.recips(n).contains(sid)).toList();
          children.add(Section('大学からの重要連絡', [
            if (imp.isEmpty) const Muted('ありません。'),
            for (final n in imp)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [Expanded(child: Text('${n['title']}')), st.isRead(n, sid) ? const Tag('本人確認済み') : const Tag('本人未確認', color: caution)]),
              ),
          ]));
        }
        if (sh['fee'] == true) {
          children.add(Section('学費', [
            Row(children: [const Expanded(child: Text('春学期 授業料　485,000円')), sid == 'S26E2002' ? const Tag('未納（期限 4/30）', color: caution) : const Tag('納入済み')]),
          ]));
        }
      }
      return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: ListView(padding: const EdgeInsets.all(16), children: children)));
    });
  }
}
