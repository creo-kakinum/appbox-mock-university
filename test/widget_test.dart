import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:uni_student_app/ai/ai_engine.dart';
import 'package:uni_student_app/data/backend.dart';
import 'package:uni_student_app/data/master.dart';
import 'package:uni_student_app/data/store.dart';

class MemBackend implements Backend {
  final _c = StreamController<void>.broadcast();
  @override
  String get label => 'テスト';
  @override
  bool get shared => false;
  @override
  Future<Map<String, Map<String, Map<String, dynamic>>>> loadAll() async => {};
  @override
  Future<void> put(String col, String id, Map<String, dynamic> doc) async {}
  @override
  Future<void> delete(String col, String id) async {}
  @override
  Future<void> clearExcept(List<String> keepCols) async {}
  @override
  Stream<void> get changes => _c.stream;
  @override
  void dispose() => _c.close();
}

void main() {
  late AppStore s;
  setUp(() async {
    s = AppStore(MemBackend());
    s.ready = true;
  });

  test('履修科目で対象を絞ると履修者だけになる', () {
    final r = s.targets({'course': 'C102'});
    expect(r.every((x) => isEnrolled(x, courseById('C102')!)), isTrue);
    expect(r.any((x) => x.id == 'S26E2001'), isTrue);
  });

  test('学生証QRは60秒を過ぎると認証できない', () {
    expect(s.verifyQr(s.qrToken('S26E2001', s.qrWin())).startsWith('✔'), isTrue);
    expect(s.verifyQr(s.qrToken('S26E2001', s.qrWin() - 1)).startsWith('✖'), isTrue);
  });

  test('パスワードを5回誤るとロックされる', () {
    String? m;
    for (var i = 0; i < 5; i++) {
      m = s.passwordLogin('gakusei@sakura.example', 'x');
    }
    expect(m, contains('ロック'));
    expect(s.passwordLogin('gakusei@sakura.example', staffPassword), contains('ロック'));
  });

  test('CSVの差分を検出し、形式エラーを返す', () {
    final ok = s.checkCsv(sampleCsv);
    expect(ok.errors, isEmpty);
    expect(ok.add.length, 1);
    expect(ok.chg.length, 1);
    expect(ok.del.length, 1);
    final ng = s.checkCsv('学籍番号,氏名,学部,学年,履修科目\nX1,山田,文学部,9,C999');
    expect(ng.errors.length, greaterThanOrEqualTo(3));
  });

  test('AIは根拠の無い質問に推測で答えない', () {
    final r = AiEngine.ruleAnswer('学食のおすすめは？', s.kbLive);
    expect(r.found, isFalse);
    final r2 = AiEngine.ruleAnswer('何単位まで履修できる？', s.kbLive);
    expect(r2.found, isTrue);
    expect(r2.refs.first, startsWith('K02'));
  });

  test('公開日前の規程はAIの参照対象にならない', () {
    final k02 = s.kbLive.firstWhere((k) => k['id'] == 'K02');
    expect(k02['ver'], 1);
    s.advance(4 * dayMs);
    expect(s.kbLive.firstWhere((k) => k['id'] == 'K02')['ver'], 2);
  });

  test('再通知は未読の学生だけに送る', () {
    final m = s.staffBy('kyomu@sakura.example')!;
    final id = s.sendNotice(m, {'type': 'notice', 'title': 't', 'body': 'b', 'important': true, 'target': <String, dynamic>{}, 'recipients': ['S26E2001', 'S26E2002']});
    s.markRead(s.notice(id)!, 'S26E2001');
    expect(s.renotify(m, s.notice(id)!), 1);
  });

  test('利用者の声：個人の予定・メモ・授業前通知・オフライン', () {
    s.addEvent('S26E2001', 'アルバイト', 0, '18:00', '21:00', 0xFF7C5CC4);
    expect(s.personalEvents('S26E2001').length, 1);
    s.saveMemo('S26E2001', 'C101', '小テストあり');
    expect(s.memoOf('S26E2001', 'C101'), '小テストあり');
    s.setOffline(true);
    expect(s.offline, isTrue);
    s.setOffline(false);
    expect(s.busTimes().length, lessThanOrEqualTo(3));
  });

  test('教職員：休講連絡・面談・安否確認・業務AI', () {
    final t = appStaffBy('kyoin@sakura.example')!;
    final n = s.teacherChange(t, courseById('C103')!, 'cancel', dateKey(s.now()), null, '');
    expect(n, greaterThan(0));
    expect(s.slotState(courseById('C103')!, 1).cancelled, isTrue);
    s.ohRequest('S26E2001', 'C102', s.ohSlots().first, '相談');
    final req = s.ohList().where((e) => e.value['sid'] == 'S26E2001').first;
    s.ohDecide(t, req.key, true);
    expect(s.ohList().firstWhere((e) => e.key == req.key).value['status'], 'ok');
    s.startSafety('訓練');
    s.answerSafety(appStaffBy('soumu@sakura.example')!, '無事', 'できる');
    expect(s.safetyAnswers().length, 1);
    expect(s.staffAnswer('出張の精算は？', '一郎').ref, '旅費規程 第8条');
    expect(s.staffAnswer('学食のおすすめは？', '一郎').ref, isNull);
  });

  test('教員：学会出張・旅費精算・公欠', () {
    final t = appStaffBy('kyoin@sakura.example')!;
    final cf = confById('CF1');
    expect(s.conflictsOf(t, cf).length, 2);
    expect(s.applyTrip(t, cf, 6800, 12000, 8000, '個人研究費', true), 2);
    final id = s.tripsOf(t.id).first.key;
    s.advance(3 * hourMs);
    s.tick();
    expect(s.col('trip')[id]!['status'], 'req');
    s.approveTrip(s.staffBy('dean@sakura.example')!, id);
    expect(s.col('trip')[id]!['status'], 'ok');
    s.settleTrip(id, 6500, 10500, 8000);
    s.approveSettle(s.staffBy('keiri@sakura.example')!, id);
    expect(s.col('trip')[id]!['status'], 'paid');
    expect(s.fundUse(t.id, '個人研究費').used, 18920 + 10000 + 25000);
    s.kkRequest('S26J1003', 'C102', '2027-04-26', '学会発表', '発表', '（添付なし）');
    final k = s.kkAll().firstWhere((e) => e.value['sid'] == 'S26J1003');
    s.kkDecide(t, k.key, true);
    expect(s.attended('C102', '2027-04-26', 'S26J1003'), isTrue);
    expect(yen(1234567), '¥1,234,567');
  });

  test('オープンキャンパス：予約・キャンセル待ち・繰り上げ・受付', () {
    const dk = '2027-08-07';
    expect(s.ocLeft(dk, 'P6'), lessThanOrEqualTo(0));
    final id = s.ocBook(dk, {'name': '桜井 未来', 'email': 'm@example.com', 'comp': 1}, ['P1', 'P2'], ['P6']);
    expect(s.myOc?['id'], id);
    expect(s.ocWaitNo(s.myOc!, 'P6'), 1);
    expect(s.simulateOcCancel(), isNotNull);
    expect(asList(s.myOc!['progs']).contains('P6'), isTrue);
    expect(s.ocNotes(s.myOc!).isNotEmpty, isTrue);
    expect(s.ocCheckin(id), contains('受付しました'));
    expect(s.ocCheckin(id), contains('すでに受付済み'));
    expect(s.ocFind(id, 'M@EXAMPLE.COM'), isTrue);
    s.ocCancel(id);
    expect(s.myOc, isNull);
  });
}
