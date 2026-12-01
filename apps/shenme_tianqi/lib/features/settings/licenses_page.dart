import 'package:flutter/material.dart';
import 'package:pop_ui/pop_ui.dart';

/// App 的版本：照 pubspec.yaml 的 version（去掉 + 后面的构建号），开源许可页头上显示。测试会对一遍
const appVersion = '0.1.0';

/// “设置 › 开源许可”（2026-11-26）：系列共用的许可页（pop_ui 的 [showPopLicenses]），列的是 Dart 包的许可，
/// 加上 Dart 包以外打包进 App 的第三方东西（lib/core/licenses.dart，main() 里注册；2026-12-01 起安卓带了阿里云移动推送 SDK）
Future<void> showAppLicenses(BuildContext context) => showPopLicenses(
      context,
      appName: '什么鬼天气',
      version: appVersion,
      iconAsset: 'assets/icon/icon_full.png',
    );
