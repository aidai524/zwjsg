import 'dart:convert';
import 'dart:typed_data';

import 'package:series_core/series_core.dart';

import 'models.dart';

export 'package:series_core/series_core.dart' show ApiException;

/// 后端地址：运行时用 --dart-define=API_BASE=https://你的域名/api/v1 覆盖。
/// 默认值 10.0.2.2 是安卓模拟器访问电脑本机的地址；端口和狗后端错开（8001）。
const String kApiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://10.0.2.2:8001/api/v1');

Map<String, dynamic> _data(dynamic d) => Map<String, dynamic>.from((d as Map)['data'] as Map);
List<Map<String, dynamic>> _dataList(dynamic d) =>
    ((d as Map)['data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// “什么鬼天气”的接口：登录等通用接口来自 [SeriesApiClient]。
class WeatherApi extends SeriesApiClient {
  WeatherApi({super.token}) : super(baseUrl: kApiBase);

  // ---- 天气（不用登录） ----

  Future<List<CityHit>> searchCities(String q) => request(
        () => dio.get('/cities/search', queryParameters: {'q': q}),
        (d) => _dataList(d).map(CityHit.fromJson).toList(),
      );

  /// 定位：坐标（已经四舍五入到 0.1°）换成所在的区县。服务端不存；找不到时抛 404 的 [ApiException]
  Future<CityHit> locate(double lat, double lon) => request(
        () => dio.get('/cities/locate', queryParameters: {'lat': lat, 'lon': lon}),
        (d) => CityHit.fromJson(_data(d)),
      );

  /// 接下来两小时的降水（只有中国境内有；拿不到时抛 [ApiException]，页面不显示这一块）
  Future<Minutely> minutely(String locationId) =>
      request(() => dio.get('/weather/$locationId/minutely'), (d) => Minutely.fromJson(_data(d)));

  /// 全国鬼天气榜
  Future<Board> board() => request(() => dio.get('/board'), (d) => Board.fromJson(_data(d)));

  /// 投稿页要的：能投哪些天气、字数上限
  Future<QuipMeta> quipMeta() => request(() => dio.get('/quips/meta'), (d) => QuipMeta.fromJson(_data(d)));

  // ---- 匿名使用统计（不登录，只交事件次数和随机安装号） ----

  Future<void> sendAnalytics({required String installId, required String platform, required List<Map<String, Object>> days}) =>
      request(
        () => dio.post('/analytics/events',
            data: {'install_id': installId, 'platform': platform, 'days': days}, options: SeriesApiClient.anonymous),
        (_) {},
      );

  /// 关掉统计：把这台手机交过的都删掉
  Future<void> deleteAnalytics(String installId) => request(
        () => dio.delete('/analytics/install', data: {'install_id': installId}, options: SeriesApiClient.anonymous),
        (_) {},
      );

  /// [unit] 只影响服务端拼的句子（如秋裤理由）；数字一律是摄氏度
  Future<WeatherData> weather(String locationId, {int? level, String? adm, String? unit}) => request(
        () => dio.get('/weather/$locationId', queryParameters: {
          if (level != null) 'level': level,
          if (adm != null) 'adm': adm,
          if (unit != null) 'unit': unit,
        }),
        (d) => WeatherData(_data(d)),
      );

  // ---- 城市（登录后同步） ----

  Future<List<City>> cities() => request(() => dio.get('/cities'), (d) => _dataList(d).map(City.fromJson).toList());

  Future<City> addCity(City c) => request(
        () => dio.post('/cities', data: {
          'location_id': c.locationId,
          'name': c.name,
          'adm': c.adm,
          'is_home': c.isHome,
          if (c.expiresAt != null) 'expires_at': c.expiresAt!.toUtc().toIso8601String(),
        }),
        (d) => City.fromJson(_data(d)),
      );

  Future<void> setHomeCity(int serverId) => request(() => dio.patch('/cities/$serverId', data: {'is_home': true}), (_) {});

  Future<void> deleteCity(int serverId) => request(() => dio.delete('/cities/$serverId'), (_) {});

  /// 临时城市改成长期关注
  Future<void> makeCityPermanent(int serverId) =>
      request(() => dio.patch('/cities/$serverId', data: {'expires_at': null}), (_) {});

  // ---- 关心群 ----

  Future<List<GroupBrief>> groups() =>
      request(() => dio.get('/care-groups'), (d) => _dataList(d).map(GroupBrief.fromJson).toList());

  Future<GroupDetail> createGroup(String name) =>
      request(() => dio.post('/care-groups', data: {'name': name}), (d) => GroupDetail.fromJson(_data(d)));

  Future<GroupDetail> joinGroup(String code) =>
      request(() => dio.post('/care-groups/join', data: {'invite_code': code}), (d) => GroupDetail.fromJson(_data(d)));

  /// [unit] 决定家人卡片上那句事实里的温度怎么写
  Future<GroupDetail> group(int id, {String? unit}) => request(
        () => dio.get('/care-groups/$id', queryParameters: {if (unit != null) 'unit': unit}),
        (d) => GroupDetail.fromJson(_data(d)),
      );

  Future<void> leaveGroup(int id) => request(() => dio.post('/care-groups/$id/leave'), (_) {});

  // ---- 形象（上传、下载在 SeriesApiClient 里） ----

  /// 凭“再玩我是狗”的导出码取一次卡通形象（PNG）。不登录也能用；码不对、过期时抛 [ApiException]，带着给用户看的话
  Future<Uint8List> importAvatar(String code) => request(
        () => dio.post('/avatar/import', data: {'code': code}),
        (d) => base64Decode(_data(d)['png'] as String),
      );

  /// 用回默认形象：删掉服务端存的形象
  Future<void> deleteAvatar() => request(() => dio.delete('/me/avatar'), (_) {});

  // ---- 推送（登录后） ----

  /// 登记这台手机的推送设备号（iOS 苹果推送、安卓阿里云移动推送），早安播报、预警、关心群提醒推到这里
  Future<void> registerPushDevice({required String platform, required String token, String? appVersion}) => request(
        () => dio.put('/me/push-device', data: {'platform': platform, 'token': token, 'app_version': appVersion}),
        (_) {},
      );

  /// 退出登录前：这台手机不再收这个账号的推送
  Future<void> removePushDevice(String token) =>
      request(() => dio.delete('/me/push-device', data: {'token': token}), (_) {});

  Future<SentReminder> remind({required int groupId, required int recipientId, required String phraseKey}) => request(
        () => dio.post('/reminders', data: {'care_group_id': groupId, 'recipient_id': recipientId, 'phrase_key': phraseKey}),
        (d) => SentReminder.fromJson(_data(d)),
      );

  Future<List<InboxItem>> inbox() =>
      request(() => dio.get('/reminders/inbox'), (d) => _dataList(d).map(InboxItem.fromJson).toList());

  Future<void> ack(int reminderId) => request(() => dio.post('/reminders/$reminderId/ack'), (_) {});

  // ---- 天气图鉴（登录后备份） ----

  Future<List<DexUnlock>> dex() => request(() => dio.get('/me/dex'), (d) => _dataList(d).map(DexUnlock.fromJson).toList());

  /// 把手机上的记录传上去，返回服务端合好的全部（同一项留更早的那天）
  Future<List<DexUnlock>> syncDex(List<DexUnlock> items) => request(
        () => dio.put('/me/dex', data: {'items': [for (final i in items) i.toJson()]}),
        (d) => _dataList(d).map(DexUnlock.fromJson).toList(),
      );

  // ---- 投稿吐槽（登录后才能投） ----

  Future<List<QuipSubmission>> mySubmissions() =>
      request(() => dio.get('/quips/submissions'), (d) => _dataList(d).map(QuipSubmission.fromJson).toList());

  Future<QuipSubmission> submitQuip({required String trigger, required int level, required String text}) => request(
        () => dio.post('/quips/submissions', data: {'trigger': trigger, 'level': level, 'text': text}),
        (d) => QuipSubmission.fromJson(_data(d)),
      );

  /// 静音某人（对方不知道）
  Future<void> muteUser(int userId) => request(() => dio.post('/mutes', data: {'muted_user_id': userId}), (_) {});
}
