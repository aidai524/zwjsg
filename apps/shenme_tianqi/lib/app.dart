import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:pop_ui/pop_ui.dart';

import 'core/app_state.dart';
import 'core/push_channel.dart';
import 'core/push_target.dart';
import 'features/board/board_page.dart';
import 'features/card/weather_card_page.dart';
import 'features/care/care_page.dart';
import 'features/care/group_page.dart';
import 'features/cities/cities_page.dart';
import 'features/cities/city_search_page.dart';
import 'features/dex/dex_page.dart';
import 'features/home/decision_page.dart';
import 'features/home/home_page.dart';
import 'features/home/weather_detail_page.dart';
import 'features/login/login_page.dart';
import 'features/onboarding/welcome_page.dart';
import 'features/privacy/consent_page.dart';
import 'features/privacy/privacy_page.dart';
import 'features/quips/quip_submit_page.dart';
import 'features/settings/settings_page.dart';

class ShenmeTianqiApp extends StatefulWidget {
  const ShenmeTianqiApp({super.key, required this.state});

  final AppState state;

  @override
  State<ShenmeTianqiApp> createState() => _ShenmeTianqiAppState();
}

class _ShenmeTianqiAppState extends State<ShenmeTianqiApp> {
  late final GoRouter _router = buildRouter(widget.state);

  @override
  void initState() {
    super.initState();
    // 点开推送打开对应的页面：等路由建好再接（冷启动时点的那条这时候交过来）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PushChannel.listen((data) => openPush(_router, widget.state, data));
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Pop.overlayOnLight,
      child: MaterialApp.router(
        title: '什么鬼天气',
        debugShowCheckedModeBanner: false,
        theme: Pop.theme(),
        routerConfig: _router,
      ),
    );
  }
}

/// 点开一条推送：早安播报、预警、变天提醒回首页翻到那个城市（重新取一次天气，预警看最新的）；关心群的打开对应的页，返回回到原来那页。
/// 每点开一条记一次匿名统计 push_opened（估早安推送的打开率）
void openPush(GoRouter router, AppState state, Map<String, String> data) {
  unawaited(state.analytics.record('push_opened'));
  final target = PushTarget.from(data);
  if (target == null) return;
  final i = target.locationId == null ? -1 : state.cities.indexWhere((c) => c.locationId == target.locationId);
  if (i >= 0) {
    state.currentCity = i;
    state.loadWeather(state.cities[i], force: true);
  }
  if (target.path == '/') {
    router.go('/');
  } else {
    router.push(target.path);
  }
}

/// 还没选城市时也能打开的页面
const _openPaths = {'/welcome', '/city-search', '/privacy'};

/// 还没同意隐私政策时只能看这两页
const _consentPaths = {'/consent', '/privacy'};

GoRouter buildRouter(AppState state) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: Listenable.merge([state.ready, state.consented]),
    redirect: (context, s) {
      final path = s.uri.path;
      if (!state.consented.value) return _consentPaths.contains(path) ? null : '/consent';
      if (path == '/consent') return state.ready.value ? '/' : '/welcome';
      if (!state.ready.value && !_openPaths.contains(path)) return '/welcome';
      return null;
    },
    routes: [
      GoRoute(path: '/consent', builder: (_, __) => const ConsentPage()),
      GoRoute(path: '/privacy', builder: (_, __) => const PrivacyPage()),
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomePage()),
      GoRoute(
        path: '/city-search',
        builder: (_, s) => CitySearchPage(onboarding: s.uri.queryParameters['onboarding'] == '1'),
      ),
      GoRoute(path: '/', builder: (_, __) => const HomePage()),
      GoRoute(
        path: '/decision/:key',
        builder: (_, s) => DecisionPage(decisionKey: s.pathParameters['key']!, locationId: s.uri.queryParameters['city'] ?? ''),
      ),
      GoRoute(path: '/cities', builder: (_, __) => const CitiesPage()),
      GoRoute(path: '/detail/:locationId', builder: (_, s) => WeatherDetailPage(locationId: s.pathParameters['locationId']!)),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsPage()),
      GoRoute(path: '/card/:locationId', builder: (_, s) => WeatherCardPage(locationId: s.pathParameters['locationId']!)),
      GoRoute(path: '/login', builder: (_, s) => LoginPage(next: s.uri.queryParameters['next'])),
      GoRoute(
        path: '/care',
        builder: (_, s) => CarePage(initialTab: s.uri.queryParameters['tab'] == 'inbox' ? 1 : 0),
      ),
      GoRoute(path: '/care/:id', builder: (_, s) => GroupPage(groupId: int.parse(s.pathParameters['id']!))),
      // 2026-12-01：天气图鉴、全国鬼天气榜、投稿吐槽
      GoRoute(path: '/dex', builder: (_, __) => const DexPage()),
      GoRoute(path: '/board', builder: (_, __) => const BoardPage()),
      GoRoute(path: '/quips/submit', builder: (_, __) => const QuipSubmitPage()),
    ],
  );
}
