import 'package:flutter/material.dart';

import '../data/master.dart';
import '../data/store.dart';
import 'common.dart';

/// シナリオ操作パネル（REQ-UNI-024）
/// 外部システムで起きる出来事を発生させる。本番ビルド（APP_ENV=prod）では main.dart から参照されず含まれない。
class ScenarioPanel extends StatefulWidget {
  const ScenarioPanel({super.key, this.compact = false});
  final bool compact;
  @override
  State<ScenarioPanel> createState() => _ScenarioPanelState();
}

class _ScenarioPanelState extends State<ScenarioPanel> {
  String course = courses.first.id;
  final aTitle = TextEditingController(text: '小テスト第2回'), aHours = TextEditingController(text: '28');
  String subStu = testStudents.first.id;
  String? subAssign, readNotice;
  final gateCtl = TextEditingController();
  String gate = '';
  String gateStu = testStudents.first.id;
  final termsCtl = TextEditingController(text: '窓口予約の情報を相談対応に利用する旨を追加しました。');
  int scen = 0;
  final cpT = TextEditingController(text: 'カレーライス 100円引き'), cpS = TextEditingController(text: '第2学食'), cpD = TextEditingController(text: '7');
  String cpY = '';
  String bStu = testStudents.first.id, alStu = testStudents.first.id;
  String? bCourse;

  Widget _box(String title, List<Widget> c) => SizedBox(width: widget.compact ? double.infinity : 340, child: Section(title, c));

  @override
  Widget build(BuildContext context) {
    return StoreBuilder(builder: (context) {
      final assigns = st.notices.where((n) => n['type'] == 'assign').toList();
      final sent = st.notices.where(st.staffSent).toList();
      if (subAssign == null || !assigns.any((a) => a['id'] == subAssign)) subAssign = assigns.isEmpty ? null : '${assigns.first['id']}';
      if (readNotice == null || !sent.any((a) => a['id'] == readNotice)) readNotice = sent.isEmpty ? null : '${sent.first['id']}';
      final mails = st.col('mail').values.toList()..sort((a, b) => asInt(b['at']).compareTo(asInt(a['at'])));
      return ListView(padding: const EdgeInsets.all(16), children: [
        if (!widget.compact) ...[
          Text('シナリオ操作パネル', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
        ],
        const Muted('外部システムで起きる出来事や日付の経過を発生させます。発生させた出来事は、本番で外部連携から受けた場合と同じ処理を通ります。本番用のビルドには含めません。'),
        const SizedBox(height: 12),
        Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.start, children: [
          _box('模擬時刻', [
            ValueListenableBuilder<int>(valueListenable: st.clock, builder: (c, v, _) => Text('${fmtYmd(st.now())} ${fmtHm(st.now())}', style: const TextStyle(fontSize: 20))),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in {'+10分': 10 * minMs, '+30分': 30 * minMs, '+1時間': hourMs, '+6時間': 6 * hourMs, '+1日': dayMs, '+4日': 4 * dayMs, '+30日': 30 * dayMs}.entries) OutlinedButton(onPressed: () => st.advance(e.value), child: Text(e.key)),
            ]),
            Muted('課題締切24時間前の通知、規程の公開日、アカウント削除バッチ、ロック解除の確認に使います。\nシナリオ：${st.scenarioName}'),
          ]),
          _box('オープンキャンパス', [
            Wrap(spacing: 6, runSpacing: 6, children: [
              FilledButton.tonal(onPressed: () => mockStudent.value = 'guest', child: const Text('受験生（ゲスト）の画面を開く')),
              OutlinedButton(
                onPressed: () {
                  final r = st.simulateOcCancel();
                  toast(context, r == null ? '対象の予約がありません' : '$rがキャンセルしました。キャンセル待ちを繰り上げました');
                },
                child: const Text('8/7の学食体験にキャンセルを1件発生'),
              ),
              OutlinedButton(
                onPressed: () {
                  final d = ocDates.where((x) => ocDay(x) - 12 * hourMs > st.now()).firstOrNull;
                  if (d == null) return toast(context, 'これ以降の開催日はありません');
                  st.advance(ocDay(d) - 12 * hourMs - st.now());
                  toast(context, '模擬時刻を ${fmtDt(st.now())} に進めました');
                },
                child: const Text('次の開催日の前日12時へ進める'),
              ),
            ]),
            Muted('申込 ${st.col('oc').values.where((r) => r['status'] == 'ok').length}組（アプリから）。管理Webは「入試広報」でログインすると操作できます。'),
          ]),
          _box('教職員アプリ（役割ごとの機能）', [
            const Muted('ログイン画面で「教員」「学生課職員」「教職員」を選ぶか、上の帯の利用者で教職員を選ぶと、それぞれの機能に切り替わります。'),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              FilledButton.tonal(
                onPressed: () {
                  st.startSafety('【訓練】震度5強の地震を想定した安否確認');
                  toast(context, '教職員に安否確認を発信しました');
                },
                child: const Text('教職員に安否確認を発信'),
              ),
              if (st.safetyNow != null) OutlinedButton(onPressed: st.endSafety, child: const Text('安否確認を終了')),
              OutlinedButton(
                onPressed: () {
                  final n = st.simulateOhRequest();
                  toast(context, '$nさんから面談の申し込みが届きました');
                },
                child: const Text('学生から先生への面談申し込みを発生'),
              ),
            ]),
            if (st.safetyLast != null) Muted('${st.safetyNow == null ? '終了済み' : '受付中'}：回答 ${st.safetyAnswers().length}/${appStaff.length}人 ${st.safetyAnswers().map((a) => '${a['name']}（${a['st']}）').join('、')}'),
          ]),
          _box('アプリの状態（利用者の声）', [
            const Muted('アプリを開き直したときの生体認証ロックや、大学のシステムがメンテナンス中のときの表示を再現します。'),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              OutlinedButton(
                onPressed: () {
                  st.relaunch();
                  toast(context, st.locked ? 'アプリを開き直しました（顔認証の画面が出ます）' : 'アプリを開き直しました。メニューの「顔認証・指紋で開く」をオンにすると認証画面が出ます');
                },
                child: const Text('アプリを開き直す'),
              ),
              FilterChip(label: Text(st.offline ? 'オフライン中' : 'オフラインにする'), selected: st.offline, onSelected: (v) => st.setOffline(v)),
            ]),
          ]),
          _box('LMSスタブ（IF-01）', [
            Pick<String>(label: '科目', value: course, items: {for (final c in courses) c.id: '${c.name}（${c.lms}）'}, onChanged: (v) => setState(() => course = v)),
            const SizedBox(height: 8),
            TextField(controller: aTitle, decoration: const InputDecoration(labelText: '課題名')),
            const SizedBox(height: 8),
            TextField(controller: aHours, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '締切（模擬時刻から何時間後）')),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                final h = int.tryParse(aHours.text) ?? 0;
                if (aTitle.text.trim().isEmpty || h <= 0) {
                  toast(context, '課題名と締切を入力してください');
                  return;
                }
                final m = st.lmsAssign(course, aTitle.text.trim(), h);
                toast(context, 'LMSから$m分で取り込みました（基準15分以内）');
              },
              child: const Text('LMSで課題を登録'),
            ),
            const Divider(height: 24),
            Pick<String>(label: '提出する学生', value: subStu, items: {for (final s in testStudents) s.id: '${s.id} ${s.name}'}, onChanged: (v) => setState(() => subStu = v)),
            const SizedBox(height: 8),
            if (subAssign != null) Pick<String>(label: '課題', value: subAssign!, items: {for (final a in assigns) '${a['id']}': '${a['title']}'}, onChanged: (v) => setState(() => subAssign = v)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: subAssign == null ? null : () => toast(context, st.lmsSubmit(subAssign!, subStu)), child: const Text('LMSで提出')),
          ]),
          _box('他の学生の操作', [
            if (readNotice != null) Pick<String>(label: '連絡', value: readNotice!, items: {for (final n in sent) '${n['id']}': '${n['important'] == true ? '【重要】' : ''}${n['title']}'}, onChanged: (v) => setState(() => readNotice = v)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final p in [.3, .6]) OutlinedButton(onPressed: readNotice == null ? null : () => toast(context, '${st.simulateReads(readNotice!, p)}人が既読にしました'), child: Text('${(p * 100).round()}%が既読にする')),
            ]),
            const Muted('テスト用の6名を除く模擬学生が既読操作をします。'),
          ]),
          _box('入館ゲート（学生証QRの検証）', [
            Pick<String>(label: 'QRを提示する学生', value: gateStu, items: {for (final s in testStudents) s.id: '${s.id} ${s.name}'}, onChanged: (v) => setState(() => gateStu = v)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              OutlinedButton(onPressed: () => setState(() => gate = st.verifyQr(st.qrToken(gateStu, st.qrWin()))), child: const Text('いま表示中のQRを読み取る')),
              OutlinedButton(onPressed: () => setState(() => gate = st.verifyQr(st.qrToken(gateStu, st.qrWin() - 1))), child: const Text('61秒前に撮影した画像を読み取る')),
            ]),
            const SizedBox(height: 8),
            TextField(controller: gateCtl, decoration: const InputDecoration(labelText: 'または読み取り内容を貼り付け', hintText: 'UNI1.…')),
            TextButton(onPressed: () => setState(() => gate = st.verifyQr(gateCtl.text)), child: const Text('検証')),
            if (gate.isNotEmpty) Text(gate, style: TextStyle(fontWeight: FontWeight.bold, color: gate.startsWith('✔') ? brand : alert)),
          ]),
          _box('認証アプリ（模擬）', [
            ValueListenableBuilder<int>(
              valueListenable: st.clock,
              builder: (c, v, _) => Column(children: [
                for (final s in st.staffList)
                  Row(children: [Expanded(child: Text('${s.email.split('@').first}@')), SelectableText(st.mfaCode(s.email), style: const TextStyle(fontSize: 20, letterSpacing: 2))]),
              ]),
            ),
            const Muted('30秒ごとに変わる確認コード。管理Webのログインに使います。'),
          ]),
          _box('利用規約の改訂', [
            Text('現在：第${st.termsVer}版'),
            const SizedBox(height: 8),
            TextField(controller: termsCtl, decoration: const InputDecoration(labelText: '改訂内容')),
            const SizedBox(height: 8),
            OutlinedButton(
                onPressed: () {
                  st.reviseTerms(termsCtl.text.trim());
                  toast(context, '規約を改訂しました。学生は次回表示で再同意が必要です');
                },
                child: Text('第${st.termsVer + 1}版として公開')),
          ]),
          _box('送信メール（模擬）', [
            if (mails.isEmpty) const Muted('まだありません。'),
            ...mails.take(4).map((m) => Muted('${fmtDt(asInt(m['at']))} → ${m['to']}\n${m['subject']}')),
          ]),
          _box('教室の出席コード（今日）', [
            Builder(builder: (_) {
              final d = jst(st.now()).weekday - 1;
              final dk = dateKey(st.now());
              final cs = courses.where((c) => c.day == d).toList();
              if (cs.isEmpty) return const Muted('今日は授業がありません。模擬時刻を平日に進めてください。');
              return Column(children: [
                for (final c in cs) Row(children: [Expanded(child: Text('${c.period}限 ${c.name}')), SelectableText(st.attCode(c.id, dk), style: const TextStyle(fontSize: 20, letterSpacing: 3))]),
              ]);
            }),
            const Muted('教室のスクリーンに表示されるコード。学生アプリの「出席する」で入力します。'),
          ]),
          _box('証明書の受け取り・発送', [
            Builder(builder: (_) {
              final ps = st.col('cert').entries.where((e) => e.value['status'] == '発行待ち' || e.value['status'] == '発送準備中').toList();
              if (ps.isEmpty) return const Muted('処理待ちの申請はありません。');
              return Column(children: [
                for (final e in ps)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${e.value['kind']}×${e.value['n']}'),
                    subtitle: Text('${st.stu('${e.value['sid']}')?.name ?? ''}・${'${e.value['method']}'.contains('郵送') ? '郵送' : '引換 ${e.value['code']}'}'),
                    trailing: OutlinedButton(onPressed: () => st.finishCert(e.key), child: Text('${e.value['method']}'.contains('郵送') ? '発送する' : '受け取る')),
                  ),
              ]);
            }),
          ]),
          _box('クーポン配信（APPBOX）', [
            TextField(controller: cpT, decoration: const InputDecoration(labelText: '内容')),
            const SizedBox(height: 8),
            TextField(controller: cpS, decoration: const InputDecoration(labelText: '店舗')),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: cpD, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '有効日数'))),
              const SizedBox(width: 8),
              Expanded(child: Pick<String>(label: '対象学年', value: cpY, items: const {'': '全学年', '1': '1年', '2': '2年', '3': '3年', '4': '4年'}, onChanged: (v) => setState(() => cpY = v))),
            ]),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                if (cpT.text.trim().isEmpty || cpS.text.trim().isEmpty) {
                  toast(context, '内容と店舗を入力してください');
                  return;
                }
                final n = st.sendCoupon(cpT.text.trim(), cpS.text.trim(), int.tryParse(cpD.text) ?? 7, cpY);
                toast(context, '$n人にクーポンを配信しました');
              },
              child: const Text('配信する'),
            ),
          ]),
          _box('他の学生のアンケート回答', [
            OutlinedButton(onPressed: () => toast(context, '${st.simulateSurveyAnswers()}人が回答しました'), child: const Text('配信中のアンケートに約半数が回答する')),
            const Muted('テスト用の6名を除く模擬学生が回答します。'),
          ]),
          _box('教室のビーコン（APPBOX来店検知）', [
            Builder(builder: (_) {
              final d = jst(st.now()).weekday - 1;
              final cs = courses.where((c) => c.day == d).toList();
              if (bCourse == null || !cs.any((c) => c.id == bCourse)) bCourse = cs.isEmpty ? null : cs.first.id;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Pick<String>(label: '学生', value: bStu, items: {for (final s in testStudents) s.id: '${s.id} ${s.name}'}, onChanged: (v) => setState(() => bStu = v)),
                const SizedBox(height: 8),
                if (bCourse != null) Pick<String>(label: '今日の授業', value: bCourse!, items: {for (final c in cs) c.id: '${c.period}限 ${c.name}（${c.room}）'}, onChanged: (v) => setState(() => bCourse = v)) else const Muted('今日は授業がありません。'),
                const SizedBox(height: 8),
                FilledButton(onPressed: bCourse == null ? null : () => toast(context, st.beaconEnter(bStu, bCourse!)), child: const Text('教室に入る（ビーコン検知）')),
              ]);
            }),
            const Muted('教室のビーコン圏内に入ると、コード入力なしで出席が付き、学生に通知が届きます。'),
          ]),
          _box('卒業後の表示（校友モード）', [
            Pick<String>(label: '学生', value: alStu, items: {for (final s in testStudents) s.id: '${s.id} ${s.name}${st.isAlumni(s.id) ? '（卒業後）' : ''}'}, onChanged: (v) => setState(() => alStu = v)),
            const SizedBox(height: 8),
            OutlinedButton(
                onPressed: () {
                  st.toggleAlumni(alStu);
                  toast(context, st.isAlumni(alStu) ? '卒業後の表示にしました' : '在学中の表示に戻しました');
                },
                child: const Text('卒業後の表示に切り替える／戻す')),
            const Muted('学生証が校友会員証になり、同窓会イベントや証明書発行を続けて使えます。'),
          ]),
          _box('検証データの初期化（クレオ管理者）', [
            Pick<int>(label: 'シナリオ', value: scen, items: {for (var i = 0; i < scenarios.length; i++) i: scenarios[i].name}, onChanged: (v) => setState(() => scen = v)),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: alert),
              onPressed: () async {
                final ok = await confirm(context, '初期化しますか？', '「${scenarios[scen].name}」の初期データに戻します。すべてのテスターの連絡・既読・相談などが消えます（指摘は残ります）。', ok: '初期化する', danger: true);
                if (!ok) return;
                await st.reset(scenarios[scen]);
                if (context.mounted) toast(context, '初期化しました：${scenarios[scen].name}');
              },
              child: const Text('選んだシナリオの初期データに戻す'),
            ),
          ]),
        ]),
      ]);
    });
  }
}
