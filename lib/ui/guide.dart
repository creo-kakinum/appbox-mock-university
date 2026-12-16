import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/master.dart';
import '../data/store.dart';
import 'common.dart';

const List<List<dynamic>> guideScenarios = [
  ['S1', '休講・教室変更が履修者に届く', ['管理Web：kyomu@ でログイン（確認コードは操作パネル）', '「連絡の配信」で 統計学入門・休講・今日の日付・重要 を配信', '学生アプリ（青木 遥）に通知が届き、時間割に「休講」が表示される', '教室変更を配信し、時間割の教室が変わる', '既読管理で既読率を確認し、操作パネルで他の学生を既読にしてから「未読に再通知」'], 'REQ-UNI-006/007/008/015/016'],
  ['S2', '課題締切の24時間前通知', ['操作パネルのLMSスタブで課題を登録（締切28時間後）', '学生アプリに課題の通知が届き、時間割の課題一覧に出る', '1人だけ「LMSで提出」', '模擬時刻を +6時間 進め、未提出の学生だけに締切通知が届く'], 'REQ-UNI-007/020/024'],
  ['S3', 'AI学生相談と窓口引き継ぎ', ['AI相談で「何単位まで履修できる？」と質問', '根拠の規程と「有人確認が必要」が表示される', '「窓口に引き継ぐ」で受付番号が出る。来訪予約をする', '管理Web：kyomu@ で相談に回答し、学生アプリに届く', '根拠の無い質問（例：学食のおすすめは？）で推測せず引き継ぎを案内する'], 'REQ-UNI-009/010/018'],
  ['S4', '規程改訂と公開日', ['初期化で「S3 規程改訂」を選ぶ', 'AIに上限単位を質問すると第1版（49単位）で答える', '模擬時刻を +1日 進めると第2版（46単位）で答える', '管理Web（gakusei@）のナレッジ管理で改訂し、公開日前は使われないことを確認'], 'REQ-UNI-017'],
  ['S5', '学生証・同意・アカウント', ['初回起動で同意しないと先に進めない', '通知を「許可しない」にしてもお知らせ一覧で確認できる', '学生証のQRが60秒で変わり、操作パネルで「61秒前の画像」は認証されない', '規約改訂を公開すると再同意を求められる', 'アカウント削除を申請し、+4日進めると削除され完了メールが送られる'], 'REQ-UNI-001〜005/011'],
  ['S7', '出席・図書館・証明書・クーポン・アンケート', ['今日の授業で「出席する」を押し、操作パネルの出席コードを入力する', '時間割の「出席状況」で出席率を確認する（井上 蓮は低い）', 'メニューの図書館で返却期限を延長し、貸出中の本を予約する', '証明書を申請・支払いし、操作パネルで受け取る', 'クーポンを使用し、操作パネルから新しいクーポンを配信する', '管理Webでアンケートを配信し、学生が回答して結果を確認する', '管理Web（gakusei@）の「つまずきの早期把握」で井上 蓮に面談を案内する', '配信日時を指定して予約配信し、模擬時刻を進めると届く'], '追加機能'],
  ['S8', '差別化機能', ['学生証画面の「今日のあなたへ」から、締切や休講の案内をタップして該当画面へ移る', '気持ちチェックで「つらい」を選び、学生相談室の予約に進む', '操作パネルのビーコンで「教室に入る」と、自動で出席が付き通知が届く', '管理Webで重要連絡を配信し、模擬時刻を+1日ずつ進めて自動再通知→保護者通知→未読者リスト送付を確認', '学生アプリのメニューで保護者との情報共有を許可し、表示を「保護者ビュー」に切り替えて確認', '操作パネルで卒業後の表示に切り替え、校友会員証と同窓会イベントを確認'], '差別化'],
  ['S12', 'オープンキャンパスの予約受付', ['ログイン画面の「オープンキャンパスに申し込む」（または上の帯で「受験生（ゲスト）」）から、8/7を選んでプログラムを予約→受付票（QR）を確認', '8/7の「学食体験ランチ」は満席なのでキャンセル待ちに登録', '操作パネルの「8/7の学食体験にキャンセルを1件発生」で繰り上げ→受験生の画面にお知らせ', '管理Webに入試広報でログインし「オープンキャンパス」で申込状況を確認、定員+10・一斉連絡・CSV出力', '「QRを読み取る（モック）」で当日の受付→受験生の受付票に「受付済み」', '操作パネルで前日12時へ進め、受験生の画面に前日のお知らせが出ることを確認'], '受験生'],
  ['S11', '教員の研究・学会', ['教員でログインし「研究・学会」で研究費の残高と学会の締切を確認（締切3日前にはお知らせが届く）', '「日本統計学会 春季集会」の出張を申請し、授業と重なる2コマを休講にして履修者に連絡（学生の時間割にも休講が出る）', '表示を「管理Web」にして学部長でログインし「学会出張の承認」で承認（差し戻しも試せる）→教員のアプリに通知', '模擬時刻を+30日進め、教員のアプリで領収書を撮影して旅費を精算', '管理Webに経理担当でログインし「旅費精算・研究費」で承認→振込日が決まり、教員の研究費に反映', '管理Webに教務職員でログインし「公欠の申請状況」で学生の公欠と教員の処理を確認', '学生（上田）で「統計学入門」の授業画面から公欠を申請し、教員の「学生対応」で承認→学生に通知・出席扱い'], '役割別'],
  ['S10', '教職員アプリ（役割ごとの機能）', ['ログイン画面で「教員」を選んで山本先生でログインし、今日の担当授業（民法総論）の出席コードと出席状況を確認（模擬時刻を+10分ずつ進めると出席が増える）', '担当授業から休講を連絡し、上の帯で学生（上田）に切り替えて時間割に休講が出ることを確認', '学生（青木）の授業画面「統計学入門」から面談を申し込み、教員の「面談」で承認→学生に通知', '教員で出席率70%未満の学生を「学生課に共有」→学生課職員に切り替えてホームの「教員からの共有」を確認', '学生のAI相談で「窓口に引き継ぐ」→学生課職員の「相談対応」からスマホで回答', '教職員（総務）でログインし、出勤の打刻・会議室の予約・業務AIへの質問を試す', '操作パネルで安否確認を発信し、各教職員のホームから回答'], '役割別'],
  ['S9', '利用者の声から取り入れた機能', ['時間割の授業をタップし、欠席できる残り回数・この授業の連絡・シラバス・メモを確認する', '時間割の「個人の予定」でアルバイトを追加し、学生証画面の「今日の予定」に出ることを確認', '模擬時刻を授業の10分前まで進め、教室付きの授業前通知が届くことを確認', 'メニューで「顔認証・指紋で開く」をオンにし、操作パネルの「アプリを開き直す」でロック画面を確認', '操作パネルで「オフラインにする」を押し、最後に取得した情報が見られることと、AI相談・申請が止まることを確認', 'お知らせ「定期健康診断の受診について」の添付PDFをアプリ内で開く', '学生証画面の「キャンパス」でシャトルバス・混雑状況・学内マップを確認', 'メニューの「ホーム画面ウィジェット」でプレビューを確認'], '利用者の声'],
  ['S6', '管理Webの認証・権限・CSV・ログ', ['パスワードを5回誤るとロックされ、+1時間で解除される', 'kyoin@ は多要素認証を設定するまで業務画面に入れない', '教員で「相談の有人対応」を開くと権限がない旨が表示される', 'kyomu@ で学務CSVのサンプルを検証→差分確認→反映', '操作ログに変更前後の値が記録される'], 'REQ-UNI-012/013/014/021'],
];

class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});
  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  Set<String> done = {};
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => done = (p.getStringList('guide-done') ?? []).toSet());
    });
  }

  Future<void> _toggle(String k, bool v) async {
    setState(() => v ? done.add(k) : done.remove(k));
    final p = await SharedPreferences.getInstance();
    await p.setStringList('guide-done', done.toList());
  }

  @override
  Widget build(BuildContext context) {
    return StoreBuilder(builder: (context) {
      final fb = st.col('fb').entries.toList()..sort((a, b) => asInt(b.value['at']).compareTo(asInt(a.value['at'])));
      final noPlan = fb.where((e) => (e.value['plan'] ?? '') == '').length;
      final severe = fb.where((e) => e.value['sev'] == '重大' && (e.value['plan'] ?? '') == '').length;
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text('検証ガイド・指摘一覧', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Wrap(spacing: 10, children: [
          Chip(label: Text('実施済みシナリオ ${guideScenarios.where((g) => done.contains(g[0])).length} / ${guideScenarios.length}')),
          Chip(label: Text('指摘 ${fb.length}件')),
          Chip(label: Text('対応方針が未決 $noPlan件')),
          Chip(label: Text('未解決の重大な指摘 $severe件')),
        ]),
        const SizedBox(height: 12),
        const Text('他の大学向けアプリとの違い', style: TextStyle(fontWeight: FontWeight.bold)),
        for (final r in const [
          ['今日のあなたへ', '締切・休講・返却期限・出席率などをAIがまとめ、開いた瞬間に分かる', '学生が自分で探しに行く'],
          ['届くまで追いかける配信', '未読なら24時間で自動再通知、48時間で保護者（同意者のみ）、72時間で担当職員へ。既読されやすい時刻に配信', '送って終わり。読まれたか分からない'],
          ['ビーコンで自動出席', '教室に入るだけで出席が付く（APPBOXの来店検知）', '紙・カード・コード入力'],
          ['気持ちチェックイン', '週1回ワンタップ。つらいときは相談室へつなぎ、つまずき把握に反映', '面談まで気づけない'],
          ['保護者ビュー', '本人が許可した項目だけを家族が確認できる', '郵送・電話で個別対応'],
          ['卒業後の校友モード', '同じアカウントのまま校友会員証・同窓会・証明書発行へ', '卒業で関係が切れる'],
        ])
          Card(child: ListTile(title: Text(r[0], style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('このアプリ：${r[1]}\n一般的な学内ポータル：${r[2]}'))),
        const SizedBox(height: 12),
        const Text('ログインした人ごとに使える機能', style: TextStyle(fontWeight: FontWeight.bold)),
        for (final r in const [
          ['学生', '学生証・時間割・お知らせ・AI相談・出席・図書館・証明書・クーポン・先生への面談申し込み'],
          ['教員', '教職員証・今日の担当授業・出席コードとリアルタイムの出席状況・休講/教室変更の連絡・履修者への連絡・課題の提出状況とリマインド・出席率の低い学生を学生課に共有・面談の承認・学生の公欠申請の承認・学会の予定と締切・学会出張の申請（重なる授業の休講連絡）・領収書を撮影して旅費精算・研究費の残高と使用履歴'],
          ['学生課職員', '教職員証・出退勤・対応待ちの相談にスマホで回答・今日の窓口予約・見守りが必要な学生と学生の状況・面談記録・面談の案内'],
          ['教職員', '教職員証・出退勤・会議室/公用車の予約・業務AI（休暇・出張・購入などの規程案内）'],
          ['教職員共通', '安否確認への回答・教職員向けのお知らせ・生体認証'],
          ['受験生・保護者（ログイン不要）', 'オープンキャンパスの予約（日程・プログラム選択、キャンセル待ち）・受付票（QR）・予約の変更/キャンセル・大学からのお知らせ'],
          ['入試広報（管理Web）', 'オープンキャンパスの申込状況・定員変更・当日受付（QR）・参加者への一斉連絡・CSV出力'],
        ])
          Card(child: ListTile(dense: true, title: Text(r[0], style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text(r[1]))),
        const SizedBox(height: 12),
        const Text('利用者の声から取り入れた機能', style: TextStyle(fontWeight: FontWeight.bold)),
        const Muted('他大学の学生アプリ・時間割アプリのストアレビューで多かった要望・不満への対応です。'),
        for (final v in userVoices) Card(child: ListTile(dense: true, title: Text(v[1], style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('利用者の声：${v[0]}'))),
        const SizedBox(height: 8),
        for (final g in guideScenarios)
          Card(
            child: ExpansionTile(
              leading: Checkbox(value: done.contains(g[0]), onChanged: (v) => _toggle('${g[0]}', v ?? false)),
              title: Text('${g[0]} ${g[1]}'),
              subtitle: Text('${g[3]}'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [for (var i = 0; i < (g[2] as List).length; i++) Text('${i + 1}. ${(g[2] as List)[i]}')],
            ),
          ),
        const SizedBox(height: 12),
        const Text('指摘・要望（画面から送信されたもの）', style: TextStyle(fontWeight: FontWeight.bold)),
        if (fb.isEmpty) const Muted('まだ指摘はありません。'),
        ...fb.map((e) {
          final f = e.value;
          final shot = '${f['shot'] ?? ''}';
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (shot.startsWith('data:image/'))
                  Padding(padding: const EdgeInsets.only(right: 10), child: Image.memory(base64Decode(shot.split(',').last), width: 90)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(children: [f['sev'] == '重大' ? const Tag('重大', color: alert) : const Tag('通常', color: Colors.grey), Tag('${f['kind']}'), Text('${f['screen']}')]),
                    Text('${f['text']}'),
                    Muted('${fmtDt(asInt(f['at']))}・${f['tester'] ?? ''}・${f['device'] ?? ''}'),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 220,
                      child: Pick<String>(
                        label: '対応方針',
                        value: '${f['plan'] ?? ''}',
                        items: const {'': '未決', '反映': '反映', '次期': '次期', '対応しない': '対応しない'},
                        onChanged: (v) => st.put('fb', e.key, {...f, 'plan': v}),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          );
        }),
      ]);
    });
  }
}
