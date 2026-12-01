import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/app_state.dart';
import 'core/home_widget.dart';
import 'core/licenses.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 开源许可页：补上 Dart 包以外打包进 App 的第三方东西（安卓的阿里云移动推送 SDK）
  AppLicenses.register();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(prefs);
  await state.loadAvatar();
  runApp(AppScope(state: state, child: ShenmeTianqiApp(state: state)));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    // 桌面小组件：等首页画出来再同步（要画形象图，别和首屏抢）
    HomeWidgetSync(state).start();
    // 推送：登录了的话把这台手机的设备号登记上去（不弹授权框）
    state.onOpen();
  });
}
