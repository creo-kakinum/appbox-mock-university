import 'package:flutter/material.dart';

import '../env.dart';
import 'common.dart';

/// 起動時のスプラッシュ画面
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
  late final AnimationController bar = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    pop.dispose();
    bar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0D5C4B), Color(0xFF0A4237), Color(0xFF123D52)]),
        ),
        child: SafeArea(
          child: Stack(children: [
            if (Env.isMock)
              Positioned(
                top: 12,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: alert, borderRadius: BorderRadius.circular(99)),
                  child: const Text('モック版', style: TextStyle(color: Colors.white, fontSize: 11)),
                ),
              ),
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ScaleTransition(
                  scale: CurvedAnimation(parent: pop, curve: Curves.elasticOut),
                  child: Container(
                    width: 96,
                    height: 96,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 30, offset: Offset(0, 14))]),
                    child: const Text('さ', style: TextStyle(color: brand, fontSize: 44, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('さくら学院大学', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 1)),
                const SizedBox(height: 6),
                const Text('学生・教職員アプリ', style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 22),
                SizedBox(
                  width: 120,
                  height: 3,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: AnimatedBuilder(
                      animation: bar,
                      builder: (c, _) => Stack(children: [
                        Container(color: Colors.white24),
                        Align(alignment: Alignment(-1.6 + bar.value * 3.2, 0), child: Container(width: 48, color: Colors.white)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
            const Positioned(left: 0, right: 0, bottom: 24, child: Text('Powered by APPBOX', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 11))),
          ]),
        ),
      ),
    );
  }
}

/// スプラッシュを最低1.7秒表示し、データの読み込みが終わってから本体に切り替える
class Boot extends StatefulWidget {
  const Boot({super.key, required this.child});
  final Widget child;
  @override
  State<Boot> createState() => _BootState();
}

class _BootState extends State<Boot> {
  bool minShown = false;
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => minShown = true);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st,
        builder: (c, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: minShown && st.ready ? KeyedSubtree(key: const ValueKey('app'), child: widget.child) : const SplashScreen(key: ValueKey('splash')),
        ),
      );
}
