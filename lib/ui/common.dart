import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../data/master.dart';
import '../data/store.dart';

late AppStore st;
void bindStore(AppStore s) => st = s;

/// フィードバックに付ける画面ID（各画面が自分のIDを入れる）
final ValueNotifier<String> currentScreenId = ValueNotifier<String>('');

const Color brand = Color(0xFF0D5C4B);
const Color alert = Color(0xFFE5483B);
const Color caution = Color(0xFF9A6400);

const Color brandLight = Color(0xFF22936F);
const Color brandDeep = Color(0xFF0A3F35);
const Color navy = Color(0xFF143E55);
const LinearGradient brandGradient = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF138066), brand]);

/// 全体のデザイン：落ち着いた深緑と白、柔らかい影、角丸、大きな見出し
ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b).copyWith(
    primary: dark ? const Color(0xFF4CC3A5) : brand,
    surface: dark ? const Color(0xFF17201D) : Colors.white,
  );
  final bg = dark ? const Color(0xFF0D1311) : const Color(0xFFF1F5F3);
  final field = dark ? const Color(0xFF111916) : const Color(0xFFF6F9F7);
  final line = dark ? const Color(0xFF25302C) : const Color(0xFFE2E9E5);
  final r12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    dividerColor: line,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: .3, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 3,
      shadowColor: const Color(0x2210281F),
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 46), shape: r12, textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 40), shape: r12, side: BorderSide(color: line), textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: r12, textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: field,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: scheme.primary, width: 1.6)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x2210281F),
      height: 68,
      indicatorColor: dark ? const Color(0xFF173A31) : const Color(0xFFE3F1EC),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500)),
    ),
    chipTheme: ChipThemeData(shape: const StadiumBorder(), side: BorderSide(color: line), backgroundColor: scheme.surface),
    listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)), surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: line),
  );
}

/// 校章（盾と桜）
class CrestPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final shield = Path()
      ..moveTo(w * .5, h * .07)
      ..lineTo(w * .85, h * .2)
      ..lineTo(w * .85, h * .47)
      ..cubicTo(w * .85, h * .7, w * .7, h * .85, w * .5, h * .93)
      ..cubicTo(w * .3, h * .85, w * .15, h * .7, w * .15, h * .47)
      ..lineTo(w * .15, h * .2)
      ..close();
    c.drawPath(shield, Paint()..color = const Color(0x1FFFFFFF));
    c.drawPath(shield, Paint()
      ..color = const Color(0xC0FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .03);
    c.save();
    c.translate(w * .5, h * .49);
    final petal = Paint()..color = const Color(0xFFFFD3DF);
    for (var i = 0; i < 5; i++) {
      c.drawOval(Rect.fromCenter(center: Offset(0, -h * .14), width: w * .13, height: h * .2), petal);
      c.rotate(2 * 3.14159265 / 5);
    }
    c.drawCircle(Offset.zero, w * .045, Paint()..color = const Color(0xFFF48FAC));
    c.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 地紋（同心円の細い線）
class GuillochePainter extends CustomPainter {
  GuillochePainter({this.anchor = const Alignment(1.3, -1.3), this.opacity = .08});
  final Alignment anchor;
  final double opacity;
  @override
  void paint(Canvas c, Size s) {
    final center = anchor.alongSize(s);
    final p = Paint()
      ..color = Colors.white.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (double r = 8; r < s.longestSide * 1.6; r += 8) {
      c.drawCircle(center, r, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// ゆっくり流れる光（ホログラム風）
class Sheen extends StatefulWidget {
  const Sheen({super.key});
  @override
  State<Sheen> createState() => _SheenState();
}

class _SheenState extends State<Sheen> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(seconds: 7))..repeat(reverse: true);
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: a,
          builder: (c, _) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-2.5 + a.value * 5, -1),
                end: Alignment(-1.5 + a.value * 5, 1),
                colors: const [Color(0x00FFFFFF), Color(0x24FFFFFF), Color(0x00FFFFFF)],
              ),
            ),
          ),
        ),
      );
}

/// 色付きの丸角アイコン
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, required this.bg, required this.fg, this.size = 40});
  final IconData icon;
  final Color bg, fg;
  final double size;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: dark ? Colors.white.withValues(alpha: .07) : bg, borderRadius: BorderRadius.circular(size * .32)),
      child: Icon(icon, color: dark ? fg.withValues(alpha: .9) : fg, size: size * .55),
    );
  }
}

/// ストアが変わったら作り直す
class StoreBuilder extends StatelessWidget {
  const StoreBuilder({super.key, required this.builder});
  final Widget Function(BuildContext) builder;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (c, _) => builder(c));
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = '実行する', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('戻る')),
        FilledButton(style: danger ? FilledButton.styleFrom(backgroundColor: alert) : null, onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(color: c, fontSize: 12)),
    );
  }
}

class Section extends StatelessWidget {
  const Section(this.title, this.children, {super.key});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...children,
          ]),
        ),
      );
}

class Muted extends StatelessWidget {
  const Muted(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13));
}

/// ラベル付きの選択欄
class Pick<T> extends StatelessWidget {
  const Pick({super.key, required this.label, required this.value, required this.items, required this.onChanged, this.enabled = true});
  final String label;
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) => InputDecorator(
        decoration: InputDecoration(labelText: label, enabled: enabled),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: items.containsKey(value) ? value : null,
            isExpanded: true,
            isDense: true,
            items: items.entries.map((e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: enabled ? (v) { if (v != null) onChanged(v); } : null,
          ),
        ),
      );
}

// ---------- モックの操作（上部の1行に集約） ----------
/// 帯で選んだユーザー。各画面はこれを見て、ログイン手順なしでそのユーザーの画面に切り替える
final ValueNotifier<String?> mockStudent = ValueNotifier<String?>(null);
final ValueNotifier<String?> mockStaff = ValueNotifier<String?>(null);
final ValueNotifier<String> mockGuardian = ValueNotifier<String>(testStudents[1].id);

/// 常に表示する「モック」の帯（REQ-UNI-027）。表示・ユーザー・模擬時刻・シナリオ操作を1行にまとめる
class MockBanner extends StatelessWidget {
  const MockBanner({super.key, required this.mode, required this.onMode, required this.onScenario, required this.scenarioOpen});
  final String mode; // student / admin / guardian / guide
  final ValueChanged<String> onMode;
  final VoidCallback onScenario;
  final bool scenarioOpen;
  static const views = {'student': 'スマホアプリ', 'admin': '管理Web', 'guardian': '保護者', 'guide': 'ガイド'};

  Widget _chip(String text, {bool dark = false, IconData? icon}) => Container(
        height: 28,
        padding: const EdgeInsets.only(left: 7, right: 2),
        decoration: BoxDecoration(color: dark ? const Color(0xFF14201C) : Colors.white.withValues(alpha: .95), borderRadius: BorderRadius.circular(7)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: dark ? Colors.white : const Color(0xFF14201C))),
          Icon(icon ?? Icons.arrow_drop_down, size: icon == null ? 16 : 13, color: dark ? Colors.white : const Color(0xFF14201C)),
          if (icon != null) const SizedBox(width: 4),
        ]),
      );

  Widget _menu<T>(String label, Map<T, String> items, ValueChanged<T> onSel, {String? tooltip}) => PopupMenuButton<T>(
        tooltip: tooltip ?? '',
        onSelected: onSel,
        itemBuilder: (c) => [for (final e in items.entries) PopupMenuItem<T>(value: e.key, height: 40, child: Text(e.value))],
        child: _chip(label),
      );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: alert,
      child: SizedBox(
        height: 40,
        width: double.infinity,
        child: ListenableBuilder(
          listenable: Listenable.merge([st, mockStudent, mockStaff, mockGuardian]),
          builder: (context, _) {
            // ユーザーの選択肢は表示によって変わる
            Widget? user;
            if (mode == 'student') {
              final cur = mockStudent.value;
              user = _menu<String>(cur == null ? '未ログイン' : cur == 'guest' ? '受験生（ゲスト）' : (st.stu(cur)?.name.split(' ').first ?? '${const {'教員': '教員', '学生課職員': '学生課', '教職員': '職員'}[appStaffBy(cur)?.role]} ${appStaffBy(cur)?.name.split(' ').first}'), {'': '未ログイン', for (final t in testStudents) t.id: '学生：${t.name}（${t.fac.replaceAll('学部', '')}${t.year}年）', for (final a in appStaff) a.id: '${a.role}：${a.name}（${a.dept}）', 'guest': '受験生（ゲスト）：オープンキャンパス'}, (v) => mockStudent.value = v.isEmpty ? null : v, tooltip: 'ユーザーを切り替える');
            } else if (mode == 'admin') {
              final cur = mockStaff.value;
              user = _menu<String>(cur == null ? '未ログイン' : (st.staffBy(cur)?.role ?? cur), {'': '未ログイン', for (final t in st.staffList) t.email: '${t.role}：${t.name}'}, (v) => mockStaff.value = v.isEmpty ? null : v, tooltip: 'ユーザーを切り替える');
            } else if (mode == 'guardian') {
              user = _menu<String>(guardians[mockGuardian.value] ?? '', {for (final t in testStudents) t.id: '${guardians[t.id]}（${t.name}の家族）'}, (v) => mockGuardian.value = v, tooltip: 'ご家族を切り替える');
            }
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                  child: const Text('モック', style: TextStyle(color: Color(0xFFC9372B), fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 4),
                _menu<String>(views[mode] ?? '', views, onMode, tooltip: '表示を切り替える'),
                if (user != null) ...[const SizedBox(width: 4), user],
                const SizedBox(width: 4),
                ValueListenableBuilder<int>(
                  valueListenable: st.clock,
                  builder: (c, v, _) {
                    final d = jst(st.now());
                    return _menu<int>('${d.month}/${d.day} ${d.hour}:${d.minute.toString().padLeft(2, '0')}', const {10 * minMs: '+10分進める', 30 * minMs: '+30分進める', hourMs: '+1時間進める', 6 * hourMs: '+6時間進める', dayMs: '+1日進める', 4 * dayMs: '+4日進める', 30 * dayMs: '+30日進める'}, (ms) {
                      st.advance(ms);
                      toast(context, '模擬時刻を進めました：${fmtDt(st.now())}');
                    }, tooltip: '模擬時刻を進める');
                  },
                ),
                const SizedBox(width: 4),
                InkWell(onTap: onScenario, borderRadius: BorderRadius.circular(7), child: _chip('操作', dark: !scenarioOpen, icon: scenarioOpen ? Icons.close : Icons.tune)),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// 学生証のカード（地紋・校章・流れる光）
class IdCardShell extends StatelessWidget {
  const IdCardShell({super.key, required this.child, this.colors = const [Color(0xFF0F6450), brandDeep, navy], this.crest = true});
  final Widget child;
  final List<Color> colors;
  final bool crest;
  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
          boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .45), blurRadius: 32, offset: const Offset(0, 16), spreadRadius: -12)],
        ),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: GuillochePainter())),
          const Positioned.fill(child: Sheen()),
          if (crest) Positioned(right: 14, top: 12, child: SizedBox(width: 36, height: 36, child: CustomPaint(painter: CrestPainter()))),
          Padding(padding: const EdgeInsets.all(18), child: child),
        ]),
      );
}

/// ログイン画面のキャンパスのイラスト
class CampusPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0B4A3E), Color(0xFF1F8A6F), Color(0xFFBFE6D4)], stops: [0, .55, 1]).createShader(Offset.zero & s));
    c.drawCircle(Offset(w * .77, h * .28), h * .21, Paint()..color = const Color(0x26FFE9B8));
    c.drawCircle(Offset(w * .77, h * .28), h * .14, Paint()..color = const Color(0xE6FFE9B8));
    final hill = Path()
      ..moveTo(0, h * .76)
      ..quadraticBezierTo(w * .25, h * .64, w * .5, h * .73)
      ..quadraticBezierTo(w * .75, h * .8, w, h * .68)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    c.drawPath(hill, Paint()..color = const Color(0x8C8FCBB0));
    final bx = w * .5;
    final bld = Paint()..color = const Color(0xFFF2F8F5);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bx - w * .26, h * .52, w * .52, h * .34), const Radius.circular(3)), bld);
    c.drawRect(Rect.fromLTWH(bx - w * .06, h * .32, w * .12, h * .22), bld);
    c.drawPath(Path()..moveTo(bx - w * .075, h * .33)..lineTo(bx, h * .22)..lineTo(bx + w * .075, h * .33)..close(), Paint()..color = const Color(0xFFE6F2EC));
    c.drawCircle(Offset(bx, h * .39), w * .03, Paint()..color = Colors.white);
    c.drawCircle(Offset(bx, h * .39), w * .03, Paint()
      ..color = brand
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
    final win = Paint()..color = const Color(0x380D5C4B);
    for (var r = 0; r < 4; r++) {
      for (var k = 0; k < 9; k++) {
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bx - w * .23 + k * w * .054, h * .565 + r * h * .06, w * .028, h * .036), const Radius.circular(1.5)), win);
      }
    }
    for (final t in [[.10, .80, .09], [.20, .83, .07], [.85, .78, .095], [.94, .82, .065]]) {
      final x = w * t[0], y = h * t[1], r = w * t[2];
      c.drawRect(Rect.fromLTWH(x - 3, y, 6, h - y), Paint()..color = const Color(0xFF5B4636));
      c.drawCircle(Offset(x, y - r * .4), r, Paint()..color = const Color(0xFFF7B6C8));
      c.drawCircle(Offset(x - r * .45, y - r * .1), r * .7, Paint()..color = const Color(0xFFF4A3BB));
      c.drawCircle(Offset(x + r * .5, y - r * .05), r * .6, Paint()..color = const Color(0xFFFAC4D3));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// PC表示のときに学生アプリをスマホの枠に入れる
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 390,
          height: 800,
          margin: const EdgeInsets.all(14),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFF0B0F0E), borderRadius: BorderRadius.circular(42)),
          child: ClipRRect(borderRadius: BorderRadius.circular(32), child: child),
        ),
      );
}

/// 画面からスクリーンショット付きで指摘を送る（REQ-UNI-025）
Future<void> openFeedback(BuildContext context, String screenId, GlobalKey shotKey) async {
  String? shot;
  try {
    final b = shotKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (b != null) {
      final img = await b.toImage(pixelRatio: .4);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bytes != null) shot = 'data:image/png;base64,${base64Encode(bytes.buffer.asUint8List())}';
    }
  } catch (_) {}
  if (!context.mounted) return;
  final text = TextEditingController(), name = TextEditingController();
  var kind = '不具合', sev = '通常';
  final device = '${kIsWeb ? 'Web' : defaultTargetPlatform.name} / ${MediaQuery.sizeOf(context).width.round()}×${MediaQuery.sizeOf(context).height.round()}';
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => AlertDialog(
        title: const Text('指摘・要望を送る'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Muted('画面ID $screenId・端末・日時は自動で記録します。'),
            const SizedBox(height: 8),
            Pick<String>(label: '区分', value: kind, items: const {'不具合': '不具合', '要望': '要望', '質問': '質問'}, onChanged: (v) => setS(() => kind = v)),
            const SizedBox(height: 8),
            Pick<String>(label: '重要度（重大：業務が回らない・誤った処理になる）', value: sev, items: const {'通常': '通常', '重大': '重大'}, onChanged: (v) => setS(() => sev = v)),
            const SizedBox(height: 8),
            TextField(controller: text, maxLines: 4, decoration: const InputDecoration(labelText: '内容')),
            const SizedBox(height: 8),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'お名前（任意）')),
            const SizedBox(height: 8),
            if (shot != null) Image.memory(base64Decode(shot!.split(',').last), height: 160) else const Muted('スクリーンショットを取得できませんでした'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('キャンセル')),
          FilledButton(
            onPressed: () {
              if (text.text.trim().isEmpty) return;
              st.addFeedback({'screen': screenId, 'kind': kind, 'sev': sev, 'text': text.text.trim(), 'tester': name.text.trim(), 'device': device, 'shot': shot});
              Navigator.pop(c);
              toast(context, '送信しました。ありがとうございます');
            },
            child: const Text('送信'),
          ),
        ],
      ),
    ),
  );
}
