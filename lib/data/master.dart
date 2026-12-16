// マスタデータ（学務CSVのサンプルに相当する架空の模擬データ）
// 本番では学務システムのCSV取り込み（IF-02）とLMS連携（IF-01）から作られる。

const String univName = 'さくら学院大学（架空）';
const List<String> faculties = ['経済学部', '法学部', '情報学部'];
const Map<String, String> facByCode = {'E': '経済学部', 'J': '法学部', 'I': '情報学部'};
const List<String> periodTimes = ['9:00', '10:40', '13:00', '14:40', '16:20'];
const String dayNames = '月火水木金';

const int hourMs = 3600000;
const int dayMs = 86400000;
const int minMs = 60000;

/// 模擬時刻の起点：2027/04/06(火) 9:00 JST（履修登録期）
final int baseTime = DateTime.parse('2027-04-06T00:00:00Z').millisecondsSinceEpoch;

class Course {
  final String id, name, room, teacher, lms;
  final int day, period;
  final List<String> facs;
  final List<int> years;
  const Course(this.id, this.name, this.day, this.period, this.room, this.teacher, this.facs, this.years, this.lms);
}

const List<Course> courses = [
  Course('C101', 'ミクロ経済学', 0, 1, 'A-201', '中村 教授', ['経済学部'], [1, 2], 'Moodle'),
  Course('C102', '統計学入門', 0, 3, 'B-105', '山本 准教授', faculties, [1, 2], 'Google Classroom'),
  Course('C103', '民法総論', 1, 2, 'A-301', '山本 准教授', ['法学部'], [1, 2], 'Moodle'),
  Course('C104', 'データサイエンス演習', 2, 2, '情報棟301', '伊藤 講師', ['経済学部', '情報学部'], [2, 3], 'Google Classroom'),
  Course('C105', '英語コミュニケーションII', 3, 1, 'C-12', 'Smith 講師', faculties, [2], 'Moodle'),
  Course('C106', 'プログラミング基礎', 4, 2, '情報棟201', '渡辺 准教授', ['情報学部'], [1, 2], 'Google Classroom'),
  Course('C107', 'キャリアデザイン', 3, 4, '講堂', '小林 教授', faculties, [3], 'Moodle'),
  Course('C108', 'ゼミナールI', 4, 4, 'A-405', '加藤 教授', ['経済学部', '法学部'], [3, 4], 'Moodle'),
];

Course? courseById(String? id) {
  for (final c in courses) {
    if (c.id == id) return c;
  }
  return null;
}

class Student {
  final String id, name, fac;
  final int year;
  final List<String>? enr; // 履修（CSVで明示された場合）
  const Student(this.id, this.name, this.fac, this.year, [this.enr]);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'fac': fac, 'year': year, if (enr != null) 'enr': enr};
  static Student fromJson(Map<String, dynamic> j) => Student(
        j['id'] as String,
        j['name'] as String,
        j['fac'] as String,
        (j['year'] as num).toInt(),
        j['enr'] == null ? null : List<String>.from(j['enr'] as List),
      );
}

const List<Student> testStudents = [
  Student('S26E2001', '青木 遥', '経済学部', 2, ['C101', 'C102', 'C104', 'C105']),
  Student('S26E2002', '井上 蓮', '経済学部', 2, ['C101', 'C102', 'C105']),
  Student('S26J1003', '上田 美咲', '法学部', 1, ['C102', 'C103']),
  Student('S26I2004', '江口 大翔', '情報学部', 2, ['C102', 'C104', 'C105', 'C106']),
  Student('S26E3005', '小野 結衣', '経済学部', 3, ['C104', 'C107', 'C108']),
  Student('S26J4006', '加藤 悠真', '法学部', 4, ['C107', 'C108']),
];

int fnv(String s) {
  var h = 2166136261;
  for (final u in s.codeUnits) {
    h ^= u;
    // 32bit乗算（Web版でも桁あふれしないよう16bitずつ計算）
    h = ((h * 0x193) + (((h * 0x100) & 0xFFFF) << 16)) & 0xFFFFFFFF;
  }
  return h;
}

/// 対象人数・既読率の確認用に、テスト用6名以外の模擬学生114名を決まった規則で作る
List<Student> buildRoster0() {
  const sur = ['佐藤', '鈴木', '高橋', '田中', '渡辺', '伊藤', '山本', '中村', '小林', '吉田', '山田', '松本', '林', '清水', '森', '池田', '橋本', '石川'];
  const giv = ['葵', '湊', '陽菜', '蒼', '結菜', '樹', '凛', '朝陽', '芽依', '律', '紬', '颯', '澪', '晴', '杏', '奏', '心春', '新'];
  final out = <Student>[...testStudents];
  var i = 0;
  for (final k in ['E', 'J', 'I']) {
    for (var y = 1; y <= 4; y++) {
      for (var n = 0; n < 10; n++) {
        i++;
        out.add(Student('S26$k$y${(100 + i).toString().padLeft(3, '0')}', '${sur[(i * 7) % sur.length]} ${giv[(i * 5) % giv.length]}', facByCode[k]!, y));
      }
    }
  }
  return out;
}

bool isEnrolled(Student s, Course c) {
  if (s.enr != null) return s.enr!.contains(c.id);
  return c.facs.contains(s.fac) && c.years.contains(s.year) && fnv(s.id + c.id) % 4 != 0;
}

/// AIが参照する規程・FAQ（版・公開日つき）
final List<Map<String, dynamic>> kb0 = [
  _kb('K01', 1, '履修', '教務課', '履修規程 第5条', '履修登録の期間と方法', '春学期の履修登録期間は4月5日〜4月12日。学生ポータルの「履修登録」から登録する。期間外の登録は原則認めない。', '履修登録 期間 方法 いつまで 締切 登録'),
  _kb('K02', 1, '履修', '教務課', '履修規程 第7条', '履修できる単位の上限', '1年間に履修登録できる単位数の上限は49単位とする。前年度GPAが3.0以上の者は54単位まで登録できる。', '上限 単位数 何単位 キャップ 49 GPA'),
  _kb('K02', 2, '履修', '教務課', '履修規程 第7条（2027年度改正）', '履修できる単位の上限', '1年間に履修登録できる単位数の上限は46単位とする。前年度GPAが3.0以上の者は52単位まで登録できる。', '上限 単位数 何単位 キャップ 46 GPA',
      pub: DateTime.parse('2027-04-09T15:00:00Z').millisecondsSinceEpoch),
  _kb('K03', 1, '履修', '教務課', '履修規程 第9条', '履修の追加・削除', '履修登録期間後、4月19日〜4月23日の修正期間に限り科目の追加・削除ができる。', '追加 削除 取り消し 修正 変更'),
  _kb('K04', 1, '授業', '教務課', '授業規程 第12条', '欠席と公欠', '忌引・感染症・大学が認める課外活動による欠席は、所定の届出により公欠扱いとなる。届出は欠席後1週間以内に教務課へ提出する。', '欠席 公欠 休む 病気 忌引 届出'),
  _kb('K05', 1, '授業', '教務課', '授業規程 第15条', '休講・補講の確認', '休講・教室変更・補講は学生アプリで履修者に通知する。台風等による一斉休講は大学ウェブサイトでも告知する。', '休講 補講 教室変更 台風'),
  _kb('K06', 1, '試験', '教務課', '試験規程 第8条', '追試験', '病気等やむを得ない理由で定期試験を欠席した者は、試験日から3日以内に追試験を申請できる。診断書等の証明書が必要。', '追試 試験 欠席 再試験'),
  _kb('K07', 1, '学費', '学生課', '学費規程 第4条', '学費の納入期限と延納', '春学期の学費の納入期限は4月30日。経済的理由で期限までに納入できない場合、学生課に延納を申請できる。', '学費 授業料 納入 支払い 延納 期限 振込'),
  _kb('K08', 1, '奨学金', '学生課', '奨学金要項', '奨学金の申請', '日本学生支援機構奨学金の春季募集説明会は4月中旬に実施する。申請書類は学生課で配布する。', '奨学金 給付 貸与 申請 支援機構'),
  _kb('K09', 1, '学生生活', '学生課', '学生証取扱規程 第6条', '学生証の再発行', '学生証を紛失した場合は学生課で再発行を申請する。手数料は1,000円。デジタル学生証はアプリに再ログインすると表示される。', '学生証 紛失 再発行 なくした'),
  _kb('K10', 1, '証明書', '教務課', '証明書発行要項', '各種証明書の発行', '在学証明書・成績証明書は証明書自動発行機で即日発行できる。手数料は1通200円。', '証明書 在学証明 成績証明 発行'),
  _kb('K11', 1, '学生生活', '学生課', '施設利用要項', '課外活動の施設予約', 'サークル等の施設予約は利用日の7日前までに学生課へ申請する。', 'サークル 施設 予約 部活 課外活動'),
  _kb('K12', 1, 'IT', '学生課', '情報センター利用案内', '学内Wi-Fiとアカウント', '学内Wi-Fiは大学アカウントで接続できる。パスワードを忘れた場合は情報センター窓口で再設定する。', 'wifi Wi-Fi ネット パスワード アカウント 接続'),
];

Map<String, dynamic> _kb(String id, int ver, String cat, String dept, String rule, String title, String body, String kw, {int? pub}) => {
      'id': id,
      'ver': ver,
      'cat': cat,
      'dept': dept,
      'rule': rule,
      'title': title,
      'body': body,
      'kw': kw,
      'year': 2027,
      'pub': pub ?? (baseTime - 200 * dayMs),
    };

List<Map<String, dynamic>> notices0() => [
      {'id': 'N0', 'type': 'notice', 'att': '健康診断の日程表.pdf', 'title': '定期健康診断の受診について', 'body': '4月12日〜16日に体育館で定期健康診断を実施します。全学生が対象です。日程は学部ごとに異なります。', 'important': true, 'target': <String, dynamic>{}, 'createdAt': baseTime - 26 * hourMs, 'by': '教務課'},
      {'id': 'N1', 'type': 'notice', 'title': '図書館の開館時間変更', 'body': '4月から平日の開館時間を21時までに延長します。', 'important': false, 'target': <String, dynamic>{}, 'createdAt': baseTime - 50 * hourMs, 'by': '教務課'},
      {'id': 'SN1', 'type': 'notice', 'staff': true, 'title': '4月度 教授会の開催について', 'body': '4月15日（木）14:40から大会議室で教授会を開催します。議題：2027年度 授業運営について、学生支援体制について。資料は前日までに配布します。', 'important': false, 'recipients': ['kyoin@sakura.example'], 'createdAt': baseTime - 20 * hourMs, 'by': '学部事務室'},
      {'id': 'SN2', 'type': 'notice', 'staff': true, 'title': '全教職員向け FD・SD研修のご案内', 'body': '4月20日（火）16:20から「学生対応と個人情報の取り扱い」をテーマに研修を行います。オンライン参加も可能です。', 'important': false, 'recipients': [for (final a in appStaff) a.id], 'createdAt': baseTime - 30 * hourMs, 'by': '人事課'},
      {'id': 'SN3', 'type': 'notice', 'staff': true, 'title': '学生課 窓口の受付時間変更（4月）', 'body': '履修登録期間中（4/6〜4/16）は、学生課の窓口を8:45から開けます。昼休みも交代で対応します。', 'important': false, 'recipients': ['gakusei@sakura.example', 'soumu@sakura.example'], 'createdAt': baseTime - 8 * hourMs, 'by': '学生課'},
      {'id': 'A0', 'type': 'assign', 'courseId': 'C102', 'title': '統計学入門 レポート1', 'body': '記述統計に関するレポートを提出してください。', 'src': 'Google Classroom', 'due': baseTime + 30 * hourMs, 'lmsAt': baseTime - 48 * hourMs, 'importedAt': baseTime - 48 * hourMs + 6 * minMs, 'target': {'course': 'C102'}, 'createdAt': baseTime - 48 * hourMs + 6 * minMs, 'by': 'LMS連携'},
    ];

class Staff {
  final String email, name, role, dept;
  final bool mfa;
  final List<String> courses;
  const Staff(this.email, this.name, this.role, this.dept, this.mfa, [this.courses = const []]);
  Staff copyWith({String? role, bool? mfa}) => Staff(email, name, role ?? this.role, dept, mfa ?? this.mfa, courses);
}

const List<Staff> staff0 = [
  Staff('kyomu@sakura.example', '教務 太郎', '教務職員', '教務課', true),
  Staff('gakusei@sakura.example', '佐々木 花子', '学生課職員', '学生課', true),
  Staff('kyoin@sakura.example', '山本 准教授', '教員', '経済学部', false, ['C102', 'C103']),
  Staff('admin@sakura.example', '情報 管理者', 'システム管理者', '情報センター', true),
  Staff('dean@sakura.example', '経済 学部長', '学部長', '経済学部', true),
  Staff('keiri@sakura.example', '経理 次郎', '経理担当', '経理課', true),
  Staff('koho@sakura.example', '広報 さくら', '入試広報', '入試広報課', true),
];
const String staffPassword = 'Mock#2027';

const List<List<String>> adminScreens = [
  ['dash', 'ダッシュボード'],
  ['send', '連絡の配信'],
  ['reads', '既読管理'],
  ['survey', 'アンケート'],
  ['inbox', '相談の有人対応'],
  ['risk', 'つまずきの早期把握'],
  ['kb', 'ナレッジ管理'],
  ['analytics', '質問傾向の分析'],
  ['csv', '学務データ取り込み'],
  ['audit', '操作ログ'],
  ['users', '利用者・権限・連携'],
  ['trip', '学会出張の承認'],
  ['settle', '旅費精算・研究費'],
  ['kk', '公欠の申請状況'],
  ['oc', 'オープンキャンパス'],
];

const Map<String, List<String>> rolePerms = {
  '入試広報': ['oc'],
  '学部長': ['trip', 'kk'],
  '経理担当': ['settle'],
  '教務職員': ['dash', 'send', 'reads', 'survey', 'inbox', 'risk', 'csv', 'audit', 'kk'],
  '学生課職員': ['dash', 'survey', 'inbox', 'risk', 'kb', 'analytics'],
  '教員': ['dash', 'send', 'reads', 'survey'],
  'システム管理者': ['dash', 'users', 'audit', 'csv'],
};

const Map<String, String> typeLabel = {
  'survey': 'アンケート',
  'coupon': 'クーポン',
  'notice': 'お知らせ',
  'safety': '安否確認',
  'cancel': '休講',
  'room': '教室変更',
  'assign': '課題',
  'remind': '締切通知',
  'reply': '相談の回答',
};

class Scenario {
  final String name;
  final int adv;
  final int terms;
  const Scenario(this.name, this.adv, this.terms);
}

const List<Scenario> scenarios = [
  Scenario('標準（全シナリオ共通・4/6 9:00）', 0, 1),
  Scenario('S3 規程改訂（4/9 23:00 から開始）', 3 * dayMs + 14 * hourMs, 1),
  Scenario('S5 規約改訂後の再同意', 0, 2),
];

const String sampleCsv = '''学籍番号,氏名,学部,学年,履修科目
S26E2001,青木 遥,経済学部,3,C101;C102;C104;C105
S26E2002,井上 蓮,経済学部,2,C101;C102;C105
S26J1003,上田 美咲,法学部,1,C102;C103
S26I2004,江口 大翔,情報学部,2,C102;C104;C105;C106
S26E3005,小野 結衣,経済学部,3,C104;C107;C108
S26I1901,新井 翼,情報学部,1,C102;C106''';

// ---------- 追加機能のマスタ（架空） ----------
class Book {
  final String id, title, author;
  const Book(this.id, this.title, this.author);
}

const List<Book> catalog = [
  Book('B1', '統計学がわかる本', '山田 一郎'),
  Book('B2', 'ミクロ経済学入門', '佐々木 学'),
  Book('B3', '英語で学ぶ経済', 'J. Brown'),
  Book('B4', '民法の基礎', '高木 法子'),
  Book('B5', 'はじめてのプログラミング', '青山 光'),
  Book('B6', 'データサイエンス実践', '森 健'),
  Book('B7', 'キャリアをつくる20の問い', '中川 誠'),
  Book('B8', 'レポートの書き方', '石井 文'),
];

/// 貸出中の本（学生ID → [本ID, 模擬時刻の起点からの返却期限(日)]）
const Map<String, List<List<Object>>> loan0 = {
  'S26E2001': [['B1', 3], ['B2', -1]],
  'S26E2002': [['B3', 6]],
  'S26J1003': [['B4', 1]],
  'S26I2004': [['B5', 9], ['B6', 2]],
  'S26E3005': [['B7', 4]],
};

const List<List<Object>> certKinds = [['在学証明書', 200], ['成績証明書', 200], ['卒業見込証明書', 200], ['学割証', 0]];
const List<String> certMethods = ['証明書自動発行機（学内）', 'コンビニのマルチコピー機', '郵送（3〜5日）'];
const List<String> payMethods = ['学内電子マネー', 'クレジットカード', 'コンビニ払い'];

List<Map<String, dynamic>> coupons0() => [
      {'id': 'CP1', 'title': '日替わり定食 50円引き', 'shop': '第1学食', 'until': baseTime + 4 * dayMs, 'note': '1人1回', 'years': <int>[]},
      {'id': 'CP2', 'title': 'ノート・ルーズリーフ 10%オフ', 'shop': '購買部', 'until': baseTime + 20 * dayMs, 'note': '1人1回', 'years': <int>[]},
      {'id': 'CP3', 'title': 'ドリンクSサイズ 1杯無料', 'shop': '学内カフェ', 'until': baseTime + 10 * dayMs, 'note': '新入生限定', 'years': [1]},
    ];

// ---------- 差別化機能のマスタ（架空） ----------
const List<String> moods = ['とても良い', '良い', 'ふつう', '少し不安', 'つらい'];
const Map<String, String> guardians = {
  'S26E2001': '青木 由美（母）',
  'S26E2002': '井上 修（父）',
  'S26J1003': '上田 恵子（母）',
  'S26I2004': '江口 誠（父）',
  'S26E3005': '小野 真理（母）',
  'S26J4006': '加藤 智子（母）',
};
List<Map<String, dynamic>> alumniEvents() => [
      {'id': 'E1', 't': 'ホームカミングデー2027', 'd': baseTime + 40 * dayMs, 'p': '本学キャンパス'},
      {'id': 'E2', 't': '業界別OB・OG交流会（IT・金融）', 'd': baseTime + 18 * dayMs, 'p': 'オンライン'},
      {'id': 'E3', 't': '卒業生のためのキャリア相談会', 'd': baseTime + 25 * dayMs, 'p': '東京サテライト'},
    ];

// ---------- 利用者の声から取り入れた機能のマスタ（架空） ----------
const Map<String, List<int>> courseColors = {
  'C101': [0xFFE3F1EC, 0xFF0D5C4B],
  'C102': [0xFFE7EEFB, 0xFF2C5AA0],
  'C103': [0xFFF6EFE1, 0xFF8A6116],
  'C104': [0xFFF2E9FB, 0xFF6B3FA0],
  'C105': [0xFFFDE9E7, 0xFFC2372B],
  'C106': [0xFFE2F4F7, 0xFF1F7A8C],
  'C107': [0xFFFFF1DC, 0xFF9A6400],
  'C108': [0xFFECE9F7, 0xFF4B3F9A],
};
const Map<String, String> syllabus = {
  'C101': '需要と供給、消費者行動、企業行動、市場の失敗までを扱う。評価：期末試験60%・小テスト40%。',
  'C102': '記述統計から推測統計の基礎まで。Excelを使った演習あり。評価：レポート50%・試験50%。',
  'C103': '民法の基本原則と総則を判例とともに学ぶ。評価：期末試験100%。',
  'C104': 'Pythonによるデータ分析の演習。毎回の課題提出が必須。評価：課題70%・発表30%。',
  'C105': '日常・学術場面での英語コミュニケーション。評価：参加40%・発表30%・試験30%。',
  'C106': 'プログラミングの基礎（変数・条件分岐・繰り返し・関数）。評価：課題60%・試験40%。',
  'C107': '自己理解とキャリア形成。外部講師の講演あり。評価：レポート100%。',
  'C108': '専門分野の文献講読と研究発表。評価：発表・討論100%。',
};
const int maxAbsence = 4;
const List<List<String>> userVoices = [
  ['授業開始前の通知があると遅刻しにくい（UNIPA）', '授業開始10分前に教室と一緒に通知'],
  ['バイトや部活の予定も時間割で管理したい（UNIPA・Penmark）', '個人の予定を時間割に登録し、今日の予定にも表示'],
  ['授業ごとに未読の掲示や出欠回数を見たい（UNIPA・時間割アプリ）', '授業をタップで、未読の連絡・欠席できる残り回数・シラバス・メモ'],
  ['ログイン画面に頻繁に戻される（UNIPA）', '一度ログインすれば、生体認証だけで開ける'],
  ['深夜メンテナンス中は時間割や掲示が見られない（UNIPA）', 'オフラインでも最後に取得した学生証・時間割・お知らせを表示'],
  ['添付ファイルをダウンロードしないと見られない（UNIPA）', 'PDFをアプリ内でそのまま表示'],
  ['シャトルバスの時刻や空いている席を知りたい（各大学アプリ）', 'キャンパス画面でバス・図書館・学食・PC室の混雑と学内マップ'],
  ['ホーム画面で時間割を見たい（Penmark・じかんわり表）', '次の授業・未読・今日の時間割のウィジェット'],
];

// ---------- 教職員向けアプリ（ログインした人の役割で機能が変わる） ----------
class AppStaff {
  final String id, name, title, role, dept, no, room;
  final List<String> courses;
  const AppStaff(this.id, this.name, this.title, this.role, this.dept, this.no, {this.courses = const [], this.room = ''});
}

const List<AppStaff> appStaff = [
  AppStaff('kyoin@sakura.example', '山本 誠', '准教授', '教員', '経済学部', 'F20114', courses: ['C102', 'C103'], room: '研究室 A-512'),
  AppStaff('gakusei@sakura.example', '佐々木 花子', '主任', '学生課職員', '学生課', 'E18032'),
  AppStaff('soumu@sakura.example', '総務 一郎', '係長', '教職員', '総務課', 'E15007'),
];
bool isStaffId(String? id) => id != null && id.contains('@');
AppStaff? appStaffBy(String? id) {
  for (final a in appStaff) {
    if (a.id == id) return a;
  }
  return null;
}

const List<String> loginRoles = ['学生', '教員', '学生課職員', '教職員'];
const Map<String, String> roleFeatures = {
  '学生': '学生証・時間割・お知らせ・AI相談・図書館・証明書',
  '教員': '教職員証・担当授業の出席・休講連絡・課題の提出状況・面談の申し込み',
  '学生課職員': '教職員証・相談の有人対応・学生の見守り・窓口予約・出退勤',
  '教職員': '教職員証・出退勤・会議室や公用車の予約・業務AI・安否確認',
};
const Map<String, List<int>> roleColors = {
  '教員': [0xFF2C3E70, 0xFF1C2A52, 0xFFB48A3C],
  '学生課職員': [0xFF6B3F6E, 0xFF4A2A4D, 0xFFD9A3C0],
  '教職員': [0xFF2F4F5F, 0xFF1D3440, 0xFF9BC1CF],
};
const List<List<String>> rooms = [
  ['R1', '会議室A', '10名・モニター'],
  ['R2', '会議室B', '6名'],
  ['R3', '大会議室', '40名・プロジェクター'],
  ['CAR', '公用車', '5人乗り'],
];
const List<int> roomHours = [9, 10, 11, 12, 13, 14, 15, 16, 17];
// 業務AI（教職員向けの規程・手続き）
const List<List<String>> staffKb = [
  ['年次有給休暇の申請', '年次有給休暇は、取得日の3日前までに勤怠システムで申請し、所属長の承認を受けます。半日単位でも取得できます。', '就業規則 第32条', '年休 有給 休暇 休み 半休 半日'],
  ['出張旅費の精算', '出張から戻った日から2週間以内に、領収書を添えて旅費精算を申請します。宿泊費は1泊12,000円が上限です。', '旅費規程 第8条', '出張 旅費 精算 交通費 宿泊 領収書'],
  ['備品・消耗品の購入', '5万円未満は部署の予算で購入できます。5万円以上は購買システムで見積書を添えて申請します。', '経理規程 第21条', '備品 購入 買い 消耗品 見積 物品 パソコン'],
  ['公用車の利用', '公用車はアプリの「施設予約」から予約できます。利用後は運行日誌を総務課に提出してください。', '車両管理要領 第5条', '公用車 車 運転 社用車'],
  ['給与明細の確認', '給与明細は毎月21日に教職員ポータルで公開します。紙の明細は発行していません。', '給与規程 第14条', '給与 明細 給料 振込 賞与'],
  ['在宅勤務', '在宅勤務は週2日まで、前日までに所属長の承認を得て実施できます。', '在宅勤務規程 第4条', '在宅 テレワーク リモート 自宅'],
  ['災害時の安否確認', '災害時は大学アプリの安否確認に3時間以内に回答してください。出勤できるかどうかもあわせて回答します。', '防災規程 第11条', '安否 災害 地震 台風 避難'],
];
const List<String> staffKbSuggest = ['有給休暇はいつまでに申請？', '出張の精算の期限は？', '5万円以上の備品を買いたい', '在宅勤務できる日数は？'];

// ---------- 教員：研究・学会 ----------
int jstAt(String s) => DateTime.parse('${s}Z').millisecondsSinceEpoch - 9 * hourMs;

class Conf {
  final String id, name, place, city;
  final int from, days, due, fee;
  const Conf(this.id, this.name, this.from, this.days, this.place, this.city, this.due, this.fee);
}

final List<Conf> conferences = [
  Conf('CF1', '日本統計学会 春季集会', jstAt('2027-04-19T00:00:00'), 2, '東京（青山キャンパス）', '東京', jstAt('2027-04-09T17:00:00'), 8000),
  Conf('CF2', '法と経済学会 年次大会', jstAt('2027-07-03T00:00:00'), 2, '京都（オンライン併用）', '京都', jstAt('2027-05-10T17:00:00'), 6000),
  Conf('CF3', '経済統計学会 全国研究大会', jstAt('2027-09-10T00:00:00'), 2, '札幌', '札幌', jstAt('2027-06-30T17:00:00'), 7000),
];
Conf confById(String id) => conferences.firstWhere((c) => c.id == id);
const Map<String, int> fares = {'東京': 6800, '京都': 28400, '札幌': 52600};
const Map<String, int> funds = {'個人研究費': 400000, '科研費（基盤C）': 1300000};
final List<({String fund, int t, String what, int amt})> fundHist0 = [
  (fund: '科研費（基盤C）', t: baseTime - 30 * dayMs, what: '統計解析ソフト ライセンス（1年）', amt: 132000),
  (fund: '個人研究費', t: baseTime - 20 * dayMs, what: '専門書（統計学・計量経済学）3冊', amt: 18920),
  (fund: '個人研究費', t: baseTime - 12 * dayMs, what: '日本統計学会 年会費', amt: 10000),
];
const Map<String, String> tripStatus = {'req': '承認待ち', 'ok': '承認済み', 'back': '差し戻し', 'settle': '精算中', 'paid': '精算済み'};
String yen(num n) {
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '¥$b';
}

// ---------- オープンキャンパス（受験生・保護者がゲストで予約） ----------
class OcProg {
  final String id, name, from, to, place, slot;
  final int cap;
  const OcProg(this.id, this.name, this.from, this.to, this.place, this.cap, this.slot);
}

const List<String> ocDates = ['2027-06-12', '2027-07-17', '2027-08-07', '2027-08-08'];
const List<OcProg> ocProgs = [
  OcProg('P1', '全体説明会（大学紹介・入試概要）', '10:00', '10:45', '大講堂', 300, 'a'),
  OcProg('P2', '模擬授業：経済学「値段はどう決まる？」', '11:00', '11:50', 'A棟 201教室', 90, 'b'),
  OcProg('P3', '模擬授業：法学「身近な契約のルール」', '11:00', '11:50', 'A棟 301教室', 90, 'b'),
  OcProg('P6', '学食体験ランチ（500円）', '12:00', '12:50', '第1学食', 60, 'c'),
  OcProg('P4', '模擬授業：情報学「AIと画像認識」', '13:00', '13:50', '情報棟 PC室', 90, 'd'),
  OcProg('P5', 'キャンパスツアー（在学生が案内）', '13:00', '13:40', '正門に集合', 120, 'd'),
  OcProg('P7', '個別相談（入試・奨学金・学生生活）', '14:00', '16:00', 'B棟 ラウンジ', 40, 'e'),
];
OcProg ocProg(String id) => ocProgs.firstWhere((p) => p.id == id);
String ocShort(String id) => ocProg(id).name.replaceAll(RegExp(r'（.*$'), '');
const List<String> ocSchools = ['都立さくら高等学校（架空）', '県立みなと高等学校（架空）', '私立ひかり学園高等学校（架空）', '市立あおば高等学校（架空）', '県立かえで高等学校（架空）', '私立つばさ高等学校（架空）'];
const List<String> ocGrades = ['高校1年', '高校2年', '高校3年', '既卒', '保護者のみ'];
int ocDay(String dk) => jstAt('${dk}T00:00:00');
int ocDue(String dk) => ocDay(dk) - 3 * dayMs + 17 * hourMs;
