import 'package:flutter/material.dart';

import 'data/backend.dart';
import 'data/store.dart';
import 'env.dart';
import 'ui/admin_app.dart';
import 'ui/common.dart';
import 'ui/guardian.dart';
import 'ui/guide.dart';
import 'ui/scenario_panel.dart';
import 'ui/splash.dart';
import 'ui/student_app.dart';

late final AppStore store;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // データの取得先だけを環境で切り替える（画面とロジックは共通）
  final Backend backend = LocalBackend();
  store = AppStore(backend);
  bindStore(store);
  runApp(const UniApp());
  await store.init();
}

class UniApp extends StatelessWidget {
  const UniApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Env.isMock ? '学生アプリ（モック）' : '学生アプリ',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const Boot(child: RootShell()),
    );
  }
}

enum AppMode { student, admin, panel, guide, guardian }

class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  AppMode mode = AppMode.student;
  final GlobalKey shotKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // URLで表示とユーザーを指定して開ける（例：?view=admin&user=kyomu@sakura.example）
    final q = Uri.base.queryParameters;
    mode = {'admin': AppMode.admin, 'guardian': AppMode.guardian, 'guide': AppMode.guide}[q['view']] ?? AppMode.student;
    final u = q['user'];
    if (u != null && u.isNotEmpty) {
      if (mode == AppMode.admin) {
        mockStaff.value = u;
      } else if (mode == AppMode.guardian) {
        mockGuardian.value = u;
      } else {
        mockStudent.value = u;
      }
    }
    if (q['panel'] == '1') scenarioOpen = true;
  }

  String screenId() {
    switch (mode) {
      case AppMode.student:
        return currentScreenId.value.isEmpty ? 'STU' : currentScreenId.value;
      case AppMode.admin:
        return currentScreenId.value.isEmpty ? 'ADM' : currentScreenId.value;
      case AppMode.panel:
        return 'MOCK-PANEL';
      case AppMode.guide:
        return 'MOCK-GUIDE';
      case AppMode.guardian:
        return 'GUARDIAN';
    }
  }

  bool scenarioOpen = false;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 900;
    Widget body;
    switch (mode) {
      case AppMode.student:
      case AppMode.panel:
        // PCではスマホの枠に入れて中央に置く
        body = wide && Env.isMock
            ? const Center(child: FittedBox(fit: BoxFit.contain, child: SizedBox(width: 418, height: 828, child: PhoneFrame(child: StudentApp()))))
            : const StudentApp();
      case AppMode.admin:
        body = const AdminApp();
      case AppMode.guide:
        body = Env.isMock ? const GuideScreen() : const SizedBox();
      case AppMode.guardian:
        body = const GuardianView();
    }
    const names = {AppMode.student: 'student', AppMode.panel: 'student', AppMode.admin: 'admin', AppMode.guardian: 'guardian', AppMode.guide: 'guide'};
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          if (Env.isMock)
            MockBanner(
              mode: names[mode]!,
              scenarioOpen: scenarioOpen,
              onScenario: () => setState(() => scenarioOpen = !scenarioOpen),
              onMode: (k) => setState(() {
                mode = {'student': AppMode.student, 'admin': AppMode.admin, 'guardian': AppMode.guardian, 'guide': AppMode.guide}[k]!;
                currentScreenId.value = '';
              }),
            ),
          Expanded(
            child: Stack(children: [
              Positioned.fill(child: RepaintBoundary(key: shotKey, child: body)),
              // シナリオ操作パネル（上の帯の「操作」で開閉）
              if (Env.isMock && scenarioOpen) ...[
                Positioned.fill(child: GestureDetector(onTap: () => setState(() => scenarioOpen = false), child: Container(color: Colors.black26))),
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: size.width < 480 ? size.width : 440,
                  child: Material(
                    elevation: 16,
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: Column(children: [
                      ListTile(
                        title: const Text('シナリオ操作', style: TextStyle(fontWeight: FontWeight.bold)),
                        trailing: IconButton(icon: const Icon(Icons.close), tooltip: '閉じる', onPressed: () => setState(() => scenarioOpen = false)),
                      ),
                      const Divider(height: 1),
                      const Expanded(child: ScenarioPanel(compact: true)),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
