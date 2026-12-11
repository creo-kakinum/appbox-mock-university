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

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    Widget body;
    switch (mode) {
      case AppMode.student:
        body = wide && Env.isMock
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(width: 420, child: FittedBox(fit: BoxFit.contain, alignment: Alignment.topCenter, child: SizedBox(width: 418, height: 828, child: PhoneFrame(child: StudentApp())))),
                const VerticalDivider(width: 1),
                if (Env.isMock) const Expanded(child: ScenarioPanel()),
              ])
            : const StudentApp();
      case AppMode.admin:
        body = const AdminApp();
      case AppMode.panel:
        body = Env.isMock ? const ScenarioPanel() : const SizedBox();
      case AppMode.guide:
        body = Env.isMock ? const GuideScreen() : const SizedBox();
      case AppMode.guardian:
        body = const GuardianView();
    }
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          if (Env.isMock)
            MockBanner(
              mode: mode.index,
              onMode: (i) => setState(() {
                mode = AppMode.values[i];
                currentScreenId.value = '';
              }),
            ),
          Expanded(child: RepaintBoundary(key: shotKey, child: body)),
        ]),
      ),
    );
  }
}
