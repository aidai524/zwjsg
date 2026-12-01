import 'package:flutter/widgets.dart';

import '../core/app_state.dart';

/// 打开 App、回到前台时要做的小事：匿名统计记一次打开并交上去；登录了的话登记推送设备（见 [AppState.onForeground]）
class AppHooks extends StatefulWidget {
  const AppHooks({super.key, required this.child});

  final Widget child;

  @override
  State<AppHooks> createState() => _AppHooksState();
}

class _AppHooksState extends State<AppHooks> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _foreground());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _foreground();
  }

  void _foreground() {
    if (mounted) AppScope.read(context).onForeground();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
