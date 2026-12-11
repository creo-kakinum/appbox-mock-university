import '../data/master.dart';

class AiResult {
  final bool found;
  final String answer;
  final List<String> refs; // 'K02__v1' の形
  final String? theme;
  final String engine; // llm / rule
  final String kind; // kb / chat
  final List<String> sugg; // 次の質問の候補
  const AiResult(this.found, this.answer, this.refs, this.theme, this.engine, {this.kind = 'kb', this.sugg = const []});
}

const String notFoundAnswer = 'ごめんなさい、そのご質問に当てはまる規程やFAQが見つかりませんでした。不確かな内容でお答えするのは避けたいので、窓口の職員におつなぎしますね。下の「窓口に引き継ぐ」から、この会話をそのまま担当部署へ送れます。';
const List<String> closings = ['\n\nほかにも気になることがあれば、続けて聞いてくださいね。', '\n\nわからないところがあれば、遠慮なく聞いてください。', '\n\nほかに確認したいことはありますか？'];
const String closingHuman = '\n\nただ、履修・単位・学費に関わることなので、ご自身の状況にあてはまるかは窓口で確認してもらえると安心です。';

const Map<String, String> kbQuestion = {
  'K01': '履修登録はいつまでですか？',
  'K02': '何単位まで履修できますか？',
  'K03': '履修を取り消したいときは？',
  'K04': '授業を休むときの届出は？',
  'K05': '休講はどこで確認できますか？',
  'K06': '試験を休んだら追試は受けられますか？',
  'K07': '学費の納入期限は？',
  'K08': '奨学金を申請したい',
  'K09': '学生証をなくしたら？',
  'K10': '証明書はどこで発行できますか？',
  'K11': 'サークルで施設を借りたい',
  'K12': 'Wi-Fiにつながらない',
};
const Map<String, String> kbOpen = {
  'K01': '履修登録の期間についてですね。',
  'K02': '履修できる単位数の上限についてですね。',
  'K03': '履修の追加・取り消しについてですね。',
  'K04': '授業を休むときの手続きですね。',
  'K05': '休講の確認方法についてですね。',
  'K06': '試験を受けられなかったんですね。追試験の制度があります。',
  'K07': '学費のお支払いのことですね。ご心配だと思いますので、手続きをご案内します。',
  'K08': '奨学金についてですね。',
  'K09': '学生証をなくしてしまったんですね。再発行できるので安心してください。',
  'K10': '証明書の発行についてですね。',
  'K11': '課外活動で施設を使いたいんですね。',
  'K12': 'Wi-Fiやアカウントのことですね。',
};
const List<String> starterQuestions = ['履修登録はいつまでですか？', '何単位まで履修できますか？', '学費を期限までに払えない', '学生証をなくしたら？', 'サークルで施設を借りたい'];

final List<List<dynamic>> _polite = [
  [RegExp(r'を認めない$'), 'は認められていません'],
  [RegExp(r'認めない$'), '認められていません'],
  [RegExp(r'とする$'), 'となっています'],
  [RegExp(r'できる$'), 'できます'],
  [RegExp(r'される$'), 'されます'],
  [RegExp(r'となる$'), 'となります'],
  [RegExp(r'なる$'), 'なります'],
  [RegExp(r'である$'), 'です'],
  [RegExp(r'必要$'), '必要です'],
  [RegExp(r'する$'), 'します'],
  [RegExp(r'いる$'), 'います'],
  [RegExp(r'ある$'), 'あります'],
];

/// 規程の文体（である調）を話し言葉（です・ます）にする
String polite(String body) => body.split('。').map((s) => s.trim()).where((s) => s.isNotEmpty).map((s) {
      for (final p in _polite) {
        final r = p[0] as RegExp;
        if (r.hasMatch(s)) return '${s.replaceFirst(r, p[1] as String)}。';
      }
      return RegExp(r'(ます|です|ません|ください)$').hasMatch(s) ? '$s。' : '$sです。';
    }).join();

final RegExp _follow = RegExp(r'それ|その|あれ|いつ|どこ|いくら|手数料|期限|方法|どうすれば|必要|どうやって|詳しく|ほかに|他に');

/// AI学生相談（IF-04）のアダプタ。
/// モックでは生成AIを呼ばず、規程・FAQから話し言葉の回答を組み立てて、本物の会話のように返す。
/// 本番では、このクラスを本番契約のLLM APIを呼ぶ実装に差し替える。
class AiEngine {
  Future<AiResult> answer(String safeQuestion, List<Map<String, dynamic>> kbs, {List<Map<String, String>> history = const [], String? prevKey}) async =>
      ruleAnswer(safeQuestion, kbs, prevKey: prevKey);

  static List<String> suggestFor(List<Map<String, dynamic>> kbs, Map<String, dynamic> k) {
    final same = kbs.where((x) => x['cat'] == k['cat'] && x['id'] != k['id']).map((x) => kbQuestion[x['id']]).whereType<String>().toList();
    const other = ['学生証をなくしたら？', '証明書はどこで発行できますか？', '奨学金を申請したい', '授業を休むときの届出は？'];
    return [...same, ...other.where((q) => !same.contains(q) && q != kbQuestion[k['id']])].take(3).toList();
  }

  static String _pick(Map<String, dynamic> k, String q) {
    final ss = '${k['body']}'.split('。').where((s) => s.isNotEmpty).toList();
    RegExp? want;
    if (RegExp(r'いつ|期限|期間|まで').hasMatch(q)) {
      want = RegExp(r'日|期間|まで|以内');
    } else if (RegExp(r'どこ|窓口').hasMatch(q)) {
      want = RegExp(r'課|窓口|機|で');
    } else if (RegExp(r'いくら|手数料|費用|お金').hasMatch(q)) {
      want = RegExp(r'円');
    } else if (RegExp(r'必要|持ち物|書類').hasMatch(q)) {
      want = RegExp(r'必要|書類|証明');
    }
    if (want != null) {
      final hit = ss.where(want.hasMatch).toList();
      if (hit.isNotEmpty) return '${hit.join('。')}。';
    }
    return '${k['body']}';
  }

  static String compose(Map<String, dynamic> k, String q, bool follow) =>
      '${follow ? '先ほどの「${k['title']}」の件ですね。' : (kbOpen[k['id']] ?? '「${k['title']}」についてお答えしますね。')}\n${polite(follow ? _pick(k, q) : '${k['body']}')}';

  static AiResult ruleAnswer(String q, List<Map<String, dynamic>> kbs, {String? prevKey}) {
    final t = q.trim();
    if (RegExp(r'^(こんにちは|こんばんは|おはよう|はじめまして|hello|hi\b)', caseSensitive: false).hasMatch(t)) {
      return AiResult(true, 'こんにちは！$univNameの学生相談AIです。履修や試験、学費、学生生活のことなど、気軽に聞いてくださいね。', const [], null, 'rule', kind: 'chat', sugg: starterQuestions.take(3).toList());
    }
    if (RegExp(r'ありがと|助かり|わかりました|了解').hasMatch(t)) {
      return const AiResult(true, 'どういたしまして。ほかにも気になることがあれば、いつでも聞いてくださいね。', [], null, 'rule', kind: 'chat');
    }
    if (RegExp(r'あなたは(誰|だれ|何)|何ができる|どんなこと').hasMatch(t)) {
      return const AiResult(true, '学内の規程やFAQをもとに、24時間いつでも質問にお答えするAIです。答えられない内容や、履修・学費などの大切な手続きは、窓口の職員におつなぎします。', [], null, 'rule', kind: 'chat');
    }
    final words = t.replaceAll(RegExp(r'[？?。、！!]'), ' ').toLowerCase();
    Map<String, dynamic>? best;
    var bs = 0;
    for (final k in kbs) {
      var sc = 0;
      for (final w in '${k['kw']}'.split(' ')) {
        if (w.isNotEmpty && words.contains(w.toLowerCase())) sc += w.length > 1 ? 2 : 1;
      }
      if (sc > bs) {
        bs = sc;
        best = k;
      }
    }
    if (best == null || bs < 2) {
      Map<String, dynamic>? prev;
      if (prevKey != null) {
        for (final k in kbs) {
          if (k['id'] == prevKey.split('__').first) prev = k;
        }
      }
      if (prev != null && _follow.hasMatch(t)) {
        return AiResult(true, compose(prev, t, true), ['${prev['id']}__v${prev['ver']}'], '${prev['cat']}', 'rule', sugg: suggestFor(kbs, prev));
      }
      return const AiResult(false, notFoundAnswer, [], 'その他', 'rule');
    }
    return AiResult(true, compose(best, t, false), ['${best['id']}__v${best['ver']}'], '${best['cat']}', 'rule', sugg: suggestFor(kbs, best));
  }
}
