import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:avatar_engine/avatar_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/settings/licenses_page.dart' show appVersion;
import 'analytics.dart';
import 'api_client.dart';
import 'location.dart';
import 'models.dart';
import 'push_channel.dart';
import 'temp_unit.dart';

/// 全局状态。游客也能用：城市、毒舌档位和温度单位存本机；登录后同步到服务端（关心群需要常驻城市）。
class AppState extends ChangeNotifier {
  /// [api]、[avatars]、[location] 只在测试里传，换成假的
  AppState(this._prefs, {WeatherApi? api, AvatarStore? avatars, LocationSource? location})
      : api = api ?? WeatherApi(),
        avatars = avatars ?? const FileAvatarStore(),
        location = location ?? const ChannelLocationSource() {
    _token = _prefs.getString(_kToken);
    _privacyAccepted = (_prefs.getInt(_kPrivacyVersion) ?? 0) >= privacyVersion;
    _onboarded = _prefs.getBool(_kOnboarded) ?? false;
    _snark = _prefs.getInt(_kSnark) ?? 1;
    _unit = TempUnit.fromKey(_prefs.getString(_kTempUnit));
    _preset = AvatarPreset.byName(_prefs.getString(_kPreset)) ?? AvatarPreset.fallback;
    _dex = _loadDex();
    _freshDex = [...?_prefs.getStringList(_kDexFresh)];
    final raw = _prefs.getString(_kCities);
    if (raw != null) {
      _cities = (jsonDecode(raw) as List).map((e) => City.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      // 到期的临时城市一打开就清掉（登录了的话，服务端也会自己清）
      final before = _cities.length;
      _cities.removeWhere((c) => c.isExpired(DateTime.now()));
      if (_cities.length != before) unawaited(_prefs.setString(_kCities, jsonEncode(_cities.map((c) => c.toJson()).toList())));
    }
    this.api.token = _token;
    ready.value = _isReady;
    consented.value = _privacyAccepted;
  }

  /// 给路由用：只在“能不能进首页”变化时通知。
  /// 不要把 AppState 直接当 refreshListenable：每次状态变化路由都会重算，
  /// 紧跟在后面的 pop 会被撤销，刚关掉的页面又回来了。
  final ValueNotifier<bool> ready = ValueNotifier(false);

  /// 给路由用：用户同意了当前版本的隐私政策没有
  final ValueNotifier<bool> consented = ValueNotifier(false);

  bool get _isReady => _onboarded && _cities.isNotEmpty;

  @override
  void notifyListeners() {
    ready.value = _isReady;
    consented.value = _privacyAccepted;
    super.notifyListeners();
  }

  /// 隐私政策的版本。内容有重要变化时加 1，所有人打开 App 时重新同意一次。
  /// 2：2026-11-18 可以从“再玩我是狗”导入卡通形象，登录后存服务端、关心群里的家人能看到
  /// 3：2026-11-18 天气卡能存进相册（只写入）、用系统分享面板发出去
  /// 4：2026-11-20 登录验证码短信由阿里云发送
  /// 5：2026-12-01 定位（只要大致位置，用一次查区县，不存）、匿名使用统计、投稿吐槽、天气图鉴登录后存服务端；
  ///   推送：推送设备号、安卓的阿里云移动推送 SDK、预警推送记录和最近打开日期
  static const privacyVersion = 5;

  bool _privacyAccepted = false;

  /// 第一次打开先同意隐私政策（国内商店的要求），同意之前不查天气、不请求任何权限
  bool get privacyAccepted => _privacyAccepted;

  Future<void> acceptPrivacy() async {
    _privacyAccepted = true;
    await _prefs.setInt(_kPrivacyVersion, privacyVersion);
    notifyListeners();
  }

  /// 不限制关注几个城市（2026-11-19 去掉了 5 个的上限），只和服务端一样留个防刷的上限，界面上不提
  static const maxCities = 50;
  static const _kDismissedWarnings = 'dismissed_warnings';

  /// 关掉的预警记几天：预警一般一两天就解除，过期的标识清掉
  static const dismissedWarningDays = 7;
  static const _kToken = 'token';
  static const _kOnboarded = 'onboarded';
  static const _kSnark = 'snark_level';
  static const _kTempUnit = 'temp_unit';
  static const _kCities = 'cities';
  static const _kPrivacyVersion = 'privacy_version';
  static const _kAvatarPending = 'avatar_pending_upload';
  static const _kPreset = 'avatar_preset';
  static const _kDex = 'dex_unlocks';
  static const _kDexFresh = 'dex_fresh';

  /// 登记过的推送设备号。安卓原生（PushPlugin.kt）看它判断打开 App 时要不要启动推送 SDK，名字别改
  static const _kPushToken = 'push_token';

  final SharedPreferences _prefs;
  final WeatherApi api;
  final AvatarStore avatars;
  final LocationSource location;

  /// 匿名使用统计（只记几种事件的次数，设置里能关）
  late final Analytics analytics =
      Analytics(_prefs, api, consented: () => _privacyAccepted, platform: Platform.isIOS ? 'ios' : 'android');

  String? _token;
  bool _onboarded = false;
  int _snark = 1;
  TempUnit _unit = TempUnit.celsius;
  List<City> _cities = [];
  int _currentCity = 0;

  final Map<String, WeatherData> _weather = {};
  final Map<String, DateTime> _fetchedAt = {};
  final Map<String, String> _errors = {};

  bool get isLoggedIn => _token != null;
  bool get onboarded => _onboarded;

  /// 0 正经、1 损友、2 毒舌
  int get snarkLevel => _snark;

  /// 显示温度用的单位：接口给的数字都是摄氏度，显示时用它换算
  TempUnit get tempUnit => _unit;
  List<City> get cities => List.unmodifiable(_cities);
  City? get homeCity => _cities.where((c) => c.isHome).firstOrNull ?? _cities.firstOrNull;

  /// 首页当前显示的城市；从城市页选中后要通知首页翻过去
  int get currentCity => _currentCity;
  set currentCity(int i) {
    if (_currentCity == i) return;
    _currentCity = i;
    notifyListeners();
  }

  WeatherData? weatherOf(String locationId) => _weather[locationId];
  String? errorOf(String locationId) => _errors[locationId];

  // ---- 天气 ----

  /// 10 分钟内不重复请求（服务端也有缓存），下拉刷新时 force
  Future<void> loadWeather(City city, {bool force = false}) async {
    final last = _fetchedAt[city.locationId];
    if (!force && last != null && DateTime.now().difference(last) < const Duration(minutes: 10)) return;
    try {
      final data = await api.weather(city.locationId, level: _snark, adm: city.adm, unit: _unit.key);
      _weather[city.locationId] = data;
      _fetchedAt[city.locationId] = DateTime.now();
      _errors.remove(city.locationId);
      _unlockDex(city, data);
    } on ApiException catch (e) {
      _errors[city.locationId] = e.message;
    }
    notifyListeners();
  }

  // ---- 定位 ----

  /// 用我的位置：拿大致位置（手机上已经四舍五入到 0.1°），问服务端是哪个区县。
  /// 没给权限、定位关着时抛 [LocationException]，服务端找不到时抛 [ApiException]，都带着给用户看的话
  Future<CityHit> locateCity() async {
    final (lat, lon) = await location.coarse();
    try {
      return await api.locate(lat, lon);
    } on ApiException catch (e) {
      if (e.statusCode == 404) throw ApiException('没找到你所在的城市，手动搜一下吧', statusCode: 404);
      rethrow;
    }
  }

  // ---- 天气图鉴 ----

  Map<String, DexUnlock> _dex = {};
  List<String> _freshDex = [];

  /// 解锁了哪几项（key → 哪天、在哪个城市）
  Map<String, DexUnlock> get dexUnlocks => Map.unmodifiable(_dex);

  /// 刚解锁、还没弹过庆祝的（严肃模式时先攒着，回到平常再弹）
  List<String> get freshDex => List.unmodifiable(_freshDex);

  Map<String, DexUnlock> _loadDex() {
    final raw = _prefs.getString(_kDex);
    if (raw == null) return {};
    try {
      final list = (jsonDecode(raw) as List).whereType<Map>().map((e) => DexUnlock.fromJson(Map<String, dynamic>.from(e)));
      return {for (final u in list) u.key: u};
    } on FormatException {
      return {};
    }
  }

  Future<void> _saveDex() async {
    await _prefs.setString(_kDex, jsonEncode([for (final u in _dex.values) u.toJson()]));
    await _prefs.setStringList(_kDexFresh, _freshDex);
  }

  /// 经历过才算：只在常驻城市和临时城市（出差、旅行，人在那儿）解锁，长期关注的别人的城市不算
  void _unlockDex(City city, WeatherData w) {
    if (!city.isHome && !city.isTemporary) return;
    final added = <DexUnlock>[];
    for (final key in w.dex) {
      if (_dex.containsKey(key)) continue;
      final u = DexUnlock(key: key, date: _day(DateTime.now()), city: city.name);
      _dex[key] = u;
      _freshDex.add(key);
      added.add(u);
    }
    if (added.isEmpty) return;
    unawaited(_saveDex());
    if (isLoggedIn) unawaited(_pushDex(added));
  }

  Future<void> _pushDex(List<DexUnlock> items) async {
    try {
      await api.syncDex(items);
    } on ApiException {
      // 下次登录时整体再对一遍
    }
  }

  /// 庆祝弹过了
  Future<void> dexCelebrated(String key) async {
    _freshDex.remove(key);
    await _prefs.setStringList(_kDexFresh, _freshDex);
    notifyListeners();
  }

  /// 登录后：手机上的传上去，服务端的（比如换手机前解锁的）拿回来
  Future<void> _syncDex() async {
    try {
      final merged = await api.syncDex(_dex.values.toList());
      _dex = {for (final u in merged) u.key: u};
      await _saveDex();
    } on ApiException {
      // 离线时先用手机上的
    }
  }

  // ---- 预设形象 ----

  AvatarPreset _preset = AvatarPreset.fallback;

  /// 挑的那张预设脸（和“再玩我是狗”同一套 7 张）。导入了照片形象的照片优先
  AvatarPreset get avatarPreset => _preset;

  /// 换一张脸：先存手机上，登录了再传服务端（关心群里的家人看到的是这张）
  Future<void> setAvatarPreset(AvatarPreset p) async {
    _preset = p;
    await _prefs.setString(_kPreset, p.name);
    notifyListeners();
    if (isLoggedIn) {
      try {
        await api.updateSettings({'avatar_preset': p.name});
      } on ApiException {
        // 下次登录时再传
      }
    }
  }

  // ---- 预警横幅 ----

  /// 关掉的预警：标识 → 哪天关的（yyyy-MM-dd）。只存在手机上
  late final Map<String, String> _dismissed = _loadDismissed();

  Map<String, String> _loadDismissed() {
    try {
      final raw = _prefs.getString(_kDismissedWarnings);
      if (raw == null) return {};
      final cutoff = _day(DateTime.now().subtract(const Duration(days: dismissedWarningDays)));
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          if (e.value.toString().compareTo(cutoff) >= 0) e.key.toString(): e.value.toString(),
      };
    } on FormatException {
      return {};
    }
  }

  static String _day(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// 这条预警的横幅被关掉了（只有蓝色和其他颜色的横幅能关；黄色及以上的严肃模式不能关）
  bool isWarningDismissed(Warning w) => _dismissed.containsKey(w.key);

  Future<void> dismissWarning(Warning w) async {
    _dismissed[w.key] = _day(DateTime.now());
    await _prefs.setString(_kDismissedWarnings, jsonEncode(_dismissed));
    notifyListeners();
  }

  // ---- 城市 ----

  /// 加城市。[tempDays] 不为空时是临时城市：今天算第 1 天，看满这么多天自动移除；临时城市不当常驻
  Future<void> addCity(CityHit hit, {bool makeHome = false, int? tempDays}) async {
    if (_cities.any((c) => c.locationId == hit.locationId)) {
      _currentCity = _cities.indexWhere((c) => c.locationId == hit.locationId);
      notifyListeners();
      return;
    }
    if (_cities.length >= maxCities) throw ApiException('关注的城市太多了，先删几个吧');

    // 第一个城市是常驻城市，只能长期关注
    final temporary = tempDays != null && _cities.isNotEmpty;
    var city = City(
      locationId: hit.locationId,
      name: hit.name,
      adm: hit.adm,
      isHome: !temporary && (makeHome || _cities.isEmpty),
      expiresAt: temporary ? City.expiryFor(tempDays, DateTime.now()) : null,
    );
    if (city.isHome) _cities = [for (final c in _cities) c.copyWith(isHome: false)];
    _cities.add(city);
    _currentCity = _cities.length - 1;
    await _saveCities();

    if (isLoggedIn) {
      try {
        final saved = await api.addCity(city);
        city = city.copyWith(serverId: saved.serverId);
        _cities[_cities.indexWhere((c) => c.locationId == city.locationId)] = city;
        await _saveCities();
      } on ApiException {
        // 下次登录时再同步
      }
    }
  }

  Future<void> removeCity(City city) async {
    _cities.removeWhere((c) => c.locationId == city.locationId);
    if (city.isHome && _cities.isNotEmpty) {
      // 常驻城市删了：排在最前的长期关注城市接班；全是临时城市的话，把第一个改成长期关注
      final next = _cities.indexWhere((c) => !c.isTemporary);
      final i = next < 0 ? 0 : next;
      _cities[i] = _cities[i].copyWith(isHome: true, permanent: true);
    }
    _currentCity = _currentCity.clamp(0, _cities.isEmpty ? 0 : _cities.length - 1);
    await _saveCities();
    if (isLoggedIn && city.serverId != null) {
      try {
        await api.deleteCity(city.serverId!);
      } on ApiException {
        // 忽略
      }
    }
  }

  /// 清掉到期的临时城市。打开 App、回到前台时调用；正看着的城市被清掉时翻回常驻城市
  Future<void> pruneExpiredCities([DateTime? now]) async {
    final t = now ?? DateTime.now();
    final expired = [for (final c in _cities) if (c.isExpired(t)) c];
    if (expired.isEmpty) return;
    final current = _cities.elementAtOrNull(_currentCity);
    _cities.removeWhere((c) => c.isExpired(t));
    final stillThere = current == null ? -1 : _cities.indexWhere((c) => c.locationId == current.locationId);
    _currentCity = stillThere >= 0 ? stillThere : _cities.indexWhere((c) => c.isHome).clamp(0, _cities.length);
    await _saveCities();
    if (!isLoggedIn) return;
    for (final c in expired) {
      if (c.serverId == null) continue;
      try {
        await api.deleteCity(c.serverId!);
      } on ApiException {
        // 服务端到点也会自己清
      }
    }
  }

  /// 临时城市改成长期关注
  Future<void> makePermanent(City city) async {
    final i = _cities.indexWhere((c) => c.locationId == city.locationId);
    if (i < 0 || !_cities[i].isTemporary) return;
    _cities[i] = _cities[i].copyWith(permanent: true);
    await _saveCities();
    if (isLoggedIn && city.serverId != null) {
      try {
        await api.makeCityPermanent(city.serverId!);
      } on ApiException {
        // 下次登录同步时再说
      }
    }
  }

  /// 常驻城市：关心群里家人看到的是这个城市的天气。临时城市不能当常驻
  Future<void> setHome(City city) async {
    if (city.isTemporary) throw ApiException('临时城市不能设为常驻，先改成长期关注');
    _cities = [for (final c in _cities) c.copyWith(isHome: c.locationId == city.locationId)];
    await _saveCities();
    if (isLoggedIn && city.serverId != null) {
      try {
        await api.setHomeCity(city.serverId!);
      } on ApiException {
        // 忽略
      }
    }
  }

  Future<void> _saveCities() async {
    await _prefs.setString(_kCities, jsonEncode(_cities.map((c) => c.toJson()).toList()));
    notifyListeners();
  }

  /// 登录后：本机城市传上去，再以服务端为准
  Future<void> _syncCities() async {
    try {
      var remote = await api.cities();
      for (final c in _cities) {
        if (!remote.any((r) => r.locationId == c.locationId) && remote.length < maxCities && !c.isExpired(DateTime.now())) {
          await api.addCity(c);
        }
      }
      final localHome = homeCity;
      remote = await api.cities();
      final home = remote.where((r) => r.locationId == localHome?.locationId).firstOrNull;
      if (home != null && !home.isHome && home.serverId != null) await api.setHomeCity(home.serverId!);
      _cities = await api.cities();
      await _saveCities();
    } on ApiException {
      // 离线时先用本机的
    }
  }

  // ---- 设置 ----

  Future<void> setSnark(int level) async {
    _snark = level;
    await _prefs.setInt(_kSnark, level);
    _fetchedAt.clear(); // 换档后重新取吐槽
    notifyListeners();
    if (isLoggedIn) {
      try {
        await api.updateSettings({'snark_level': level});
      } on ApiException {
        // 忽略
      }
    }
  }

  /// 换温度单位：数字马上按新单位显示；秋裤理由这类服务端拼好的句子要重新取。
  /// 登录了就同步到服务端，早安推送按这个单位写
  Future<void> setTempUnit(TempUnit unit) async {
    if (unit == _unit) return;
    _unit = unit;
    await _prefs.setString(_kTempUnit, unit.key);
    _fetchedAt.clear();
    notifyListeners();
    if (isLoggedIn) {
      try {
        await api.updateSettings({'temp_unit': unit.key});
      } on ApiException {
        // 天气请求每次都带单位，传失败只影响推送里的写法；下次登录时再同步
      }
    }
  }

  PushSettings? _push;
  bool _pushLoading = false;
  String? _pushError;

  /// 推送设置：登录后从服务端拉；没登录、还没拉到时是 null
  PushSettings? get push => _push;
  bool get pushLoading => _pushLoading;
  String? get pushError => _pushError;

  Future<void> loadPush() async {
    if (!isLoggedIn || _pushLoading) return;
    _pushLoading = true;
    _pushError = null;
    notifyListeners();
    try {
      _push = PushSettings.fromJson(await api.me());
    } on ApiException catch (e) {
      _pushError = e.message;
    } finally {
      _pushLoading = false;
      notifyListeners();
    }
  }

  /// 改推送设置：界面先改过来；传服务端失败就改回去，并抛 [ApiException]
  Future<void> updatePush(PushSettings next) async {
    final old = _push;
    if (old == null) return;
    final changes = next.changesFrom(old);
    if (changes.isEmpty) return;
    _push = next;
    notifyListeners();
    try {
      await api.updateSettings(changes);
    } on ApiException {
      _push = old;
      notifyListeners();
      rethrow;
    }
    // 打开了早安播报、预警推送或变天提醒：要用到通知了，还没问过就问一下（问过的不会再弹）
    if ((next.morningOn && !old.morningOn) || (next.alertOn && !old.alertOn) || (next.rainOn && !old.rainOn)) {
      unawaited(registerPush(ask: true));
    }
  }

  // ---- 推送设备 ----

  bool _pushTried = false;

  /// 打开 App 时：登录了的话（每次打开一次）把这台手机的设备号登记上去，换了设备号、换了账号都能跟上。
  /// 只在已经开了通知时拿设备号，不弹授权框
  Future<void> onOpen() async {
    if (!isLoggedIn || _pushTried) return;
    _pushTried = true;
    await registerPush(ask: false);
  }

  /// 拿这台手机的推送设备号交给后端。[ask] 为 true 时还没问过通知就弹系统的授权框：
  /// 只在用到推送时问（建群、进群，设置里打开早安播报或预警推送、点“打开通知”），打开 App、登录时都不问
  Future<void> registerPush({required bool ask}) async {
    if (!isLoggedIn || !_privacyAccepted) return;
    final token = await PushChannel.register(ask: ask);
    if (token == null || !isLoggedIn) return;
    try {
      await api.registerPushDevice(platform: PushChannel.platform, token: token, appVersion: appVersion);
      await _prefs.setString(_kPushToken, token);
    } on ApiException {
      // 下次打开再登记
    }
  }

  /// 这台手机开没开通知（设置页的推送那里用）
  Future<PushPermission> pushPermission() => PushChannel.permission();

  /// 设置页的“打开通知”：还没问过就弹系统的授权框，拒绝过就去系统设置里开（回来时设置页再看一次）
  Future<PushPermission> enablePush() async {
    if (await PushChannel.permission() == PushPermission.denied) {
      await PushChannel.openSettings();
      return PushPermission.denied;
    }
    await registerPush(ask: true);
    return PushChannel.permission();
  }

  /// 退出登录前：这台手机不再收这个账号的推送
  Future<void> _dropPushDevice() async {
    final token = _prefs.getString(_kPushToken);
    if (token == null) return;
    try {
      await api.removePushDevice(token);
    } on ApiException {
      // 删不掉也不要紧：下个账号在这台手机登录时设备会归过去
    }
  }

  // ---- 形象 ----

  ui.Image? _avatar;
  Uint8List? _avatarPng;

  /// 从“再玩我是狗”导入的卡通形象（贴纸）；没导入时是 null，各处用代码画的默认形象
  ui.Image? get avatar => _avatar;

  /// [avatar] 的原图（PNG）。桌面小组件按它判断形象换没换、要不要重画形象图
  Uint8List? get avatarPng => _avatarPng;

  /// App 启动时读出存在手机上的形象。登录了、上次没传上去的，顺便补传
  Future<void> loadAvatar() async {
    Uint8List? png;
    try {
      png = await avatars.load();
    } catch (_) {
      return; // 读不到就先用默认形象
    }
    if (png == null) return;
    try {
      _avatar = await _decode(png);
      _avatarPng = png;
    } catch (_) {
      return; // 图坏了也先用默认形象，可以重新导入
    }
    notifyListeners();
    // 补传放到后台，不耽误 App 打开
    if (isLoggedIn && (_prefs.getBool(_kAvatarPending) ?? false)) unawaited(_uploadPendingAvatar());
  }

  /// 凭导出码从“再玩我是狗”导入卡通形象：先存在手机上，登录了再传服务端（换手机能找回，关心群里的家人能看到）。
  /// 码不对、过期或者连不上时抛 [ApiException]，手机上原来的形象不变
  Future<void> importAvatar(String code) async {
    final png = await api.importAvatar(code);
    final ui.Image image;
    try {
      image = await _decode(png);
    } catch (_) {
      throw ApiException('导入的形象打不开，回「再玩我是狗」重新生成一个导出码试试');
    }
    await avatars.save(png);
    await _prefs.setBool(_kAvatarPending, true);
    _avatar = image;
    _avatarPng = png;
    notifyListeners();
    if (isLoggedIn) await _uploadPendingAvatar();
  }

  /// 用回默认形象。登录了先删服务端的，删不掉时抛 [ApiException]，手机上的不动
  Future<void> clearAvatar() async {
    if (isLoggedIn) await api.deleteAvatar();
    await _forgetAvatar();
    notifyListeners();
  }

  Future<void> _forgetAvatar() async {
    try {
      await avatars.delete();
    } catch (_) {
      // 删不掉也当没有
    }
    await _prefs.remove(_kAvatarPending);
    _avatar = null;
    _avatarPng = null;
  }

  Future<void> _uploadPendingAvatar() async {
    final png = _avatarPng;
    if (png == null || !isLoggedIn) return;
    try {
      await api.uploadAvatar(png);
      await _prefs.setBool(_kAvatarPending, false);
    } on ApiException catch (e) {
      // 服务端不收就不再补传，手机上的照用；没网就等下次
      if (e.statusCode == 422) await _prefs.setBool(_kAvatarPending, false);
    }
  }

  /// 登录后对一下形象：手机上有、还没传上去的就补传；手机上没有、服务端有（比如换了手机），就下载回来
  Future<void> _syncAvatar() async {
    if (_avatarPng != null) {
      if (_prefs.getBool(_kAvatarPending) ?? false) await _uploadPendingAvatar();
      return;
    }
    try {
      final url = (await api.me())['avatar_url'] as String?;
      if (url == null) return;
      final png = await api.downloadAvatar(url);
      final image = await _decode(png);
      await avatars.save(png);
      await _prefs.setBool(_kAvatarPending, false);
      _avatar = image;
      _avatarPng = png;
    } catch (_) {
      // 拉不到就先用默认形象，下次登录再试
    }
  }

  final Map<String, Future<ui.Image?>> _memberAvatars = {};

  /// 关心群里别人的形象：同一个地址只下载一次，App 开着时记住；下载不到、图坏了返回 null（用默认形象，下次再试）
  Future<ui.Image?> memberAvatar(String url) => _memberAvatars.putIfAbsent(url, () async {
        try {
          return await _decode(await api.downloadAvatar(url));
        } catch (_) {
          _memberAvatars.remove(url);
          return null;
        }
      });

  static Future<ui.Image> _decode(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> completeOnboarding() async {
    _onboarded = true;
    await _prefs.setBool(_kOnboarded, true);
    unawaited(analytics.record('onboarded'));
    notifyListeners();
  }

  // ---- 账号 ----

  Future<void> login(String phone, String code) async {
    final token = await api.smsLogin(phone, code);
    _token = token;
    api.token = token;
    await _prefs.setString(_kToken, token);
    try {
      await api.updateSettings({
        'snark_level': _snark,
        'temp_unit': _unit.key,
        'timezone': 'Asia/Shanghai',
        // 手机上挑过脸就以手机上的为准；没挑过的话，下面用服务端存的
        if (_prefs.getString(_kPreset) != null) 'avatar_preset': _preset.name,
      });
    } on ApiException {
      // 忽略
    }
    await _syncCities();
    await _syncAvatar();
    await _syncPreset();
    await _syncDex();
    notifyListeners();
    // 已经开了通知的，登录后就能收推送（没开的等用到时再问）
    _pushTried = true;
    unawaited(registerPush(ask: false));
  }

  /// 换了手机、手机上没挑过脸：用服务端存的那张
  Future<void> _syncPreset() async {
    if (_prefs.getString(_kPreset) != null) return;
    try {
      final remote = AvatarPreset.byName((await api.me())['avatar_preset'] as String?);
      if (remote == null) return;
      _preset = remote;
      await _prefs.setString(_kPreset, remote.name);
    } on ApiException {
      // 拉不到就先用呆毛
    }
  }

  Future<void> logout() async {
    await _dropPushDevice();
    try {
      await api.logout();
    } on ApiException {
      // 忽略
    }
    await _dropAccount();
  }

  Future<void> deleteAccount() async {
    await api.deleteAccount();
    await _dropAccount();
  }

  /// 退出账号只清登录信息；本机城市留着，游客照样能看天气。
  /// 导入的形象从手机上删掉（再登录时从服务端找回来）
  Future<void> _dropAccount() async {
    _token = null;
    api.token = null;
    _push = null;
    _pushError = null;
    _pushTried = false;
    await _prefs.remove(_kToken);
    // 设备号跟着账号走：服务端退出前删了（注销时连账号一起删），手机上的也忘掉，下次登录重新登记
    await _prefs.remove(_kPushToken);
    await _forgetAvatar();
    _memberAvatars.clear();
    // 图鉴跟着账号走（登录后存在服务端）：退出时从手机上删掉，再登录时找回来
    _dex = {};
    _freshDex = [];
    await _prefs.remove(_kDex);
    await _prefs.remove(_kDexFresh);
    _cities = [for (final c in _cities) City(locationId: c.locationId, name: c.name, adm: c.adm, isHome: c.isHome)];
    await _saveCities();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// 只读取、不订阅变化（在回调里用）
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
