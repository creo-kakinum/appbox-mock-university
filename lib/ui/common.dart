import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../data/store.dart';

late AppStore st;
void bindStore(AppStore s) => st = s;

/// フィードバックに付ける画面ID（各画面が自分のIDを入れる）
final ValueNotifier<String> currentScreenId = ValueNotifier<String>('');

const Color brand = Color(0xFF0D5C4B);
const Color alert = Color(0xFFE5483B);
const Color caution = Color(0xFF9A6400);

ThemeData buildTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
  );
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

/// 常に表示する「モック版」の帯（REQ-UNI-027）と表示の切り替え
class MockBanner extends StatelessWidget {
  const MockBanner({super.key, required this.mode, required this.onMode, required this.onFeedback});
  final int mode;
  final ValueChanged<int> onMode;
  final VoidCallback onFeedback;
  static const labels = ['学生アプリ', '管理Web', '操作パネル', '検証ガイド'];

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Material(
      color: alert,
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('モック版', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(narrow ? '実在の個人情報は入力しないでください' : '架空の模擬データのみ。実在の個人情報は入力しないでください'),
            ValueListenableBuilder<int>(
              valueListenable: st.clock,
              builder: (c, v, _) => Text('模擬時刻 ${fmtYmd(st.now())} ${fmtHm(st.now())}・${st.backend.label}'),
            ),
            PopupMenuButton<int>(
              tooltip: '表示を切り替える',
              onSelected: onMode,
              itemBuilder: (c) => [for (var i = 0; i < labels.length; i++) PopupMenuItem(value: i, child: Text(labels[i]))],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('表示：${labels[mode]}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  const Icon(Icons.arrow_drop_down, color: Colors.white, size: 18),
                ]),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 32)),
              onPressed: onFeedback,
              icon: const Icon(Icons.rate_review_outlined, size: 16),
              label: const Text('指摘を送る'),
            ),
          ]),
        ),
      ),
    );
  }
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
