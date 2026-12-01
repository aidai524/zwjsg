// 接口数据模型。只做解析，不做判断：带不带伞、严肃模式等结论都以服务端为准。

int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
int? _ni(dynamic v) => v == null ? null : _i(v);
String _s(dynamic v) => v?.toString() ?? '';
List<String> _strings(dynamic v) => v is List ? v.map(_s).toList() : const [];
List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

/// 关注的城市。游客存在本机；登录后同步到服务端（serverId 不为空）
class City {
  const City({required this.locationId, required this.name, this.adm, this.isHome = false, this.serverId, this.expiresAt});

  final String locationId;
  final String name;
  final String? adm;
  final bool isHome;
  final int? serverId;

  /// 临时城市（出差、旅行时看几天）到这个时间自动移除：本地日期某天的 0 点。长期关注的是 null。
  /// 常驻城市不能是临时的
  final DateTime? expiresAt;

  factory City.fromJson(Map<String, dynamic> j) => City(
        locationId: _s(j['location_id']),
        name: _s(j['name']),
        adm: j['adm'] as String?,
        isHome: j['is_home'] == true,
        serverId: j['id'] is num ? (j['id'] as num).toInt() : null,
        expiresAt: j['expires_at'] == null ? null : DateTime.tryParse(j['expires_at'].toString())?.toLocal(),
      );

  Map<String, dynamic> toJson() => {
        'location_id': locationId,
        'name': name,
        'adm': adm,
        'is_home': isHome,
        if (serverId != null) 'id': serverId,
        if (expiresAt != null) 'expires_at': expiresAt!.toUtc().toIso8601String(),
      };

  City copyWith({bool? isHome, int? serverId, DateTime? expiresAt, bool permanent = false}) => City(
        locationId: locationId,
        name: name,
        adm: adm,
        isHome: isHome ?? this.isHome,
        serverId: serverId ?? this.serverId,
        expiresAt: permanent ? null : (expiresAt ?? this.expiresAt),
      );

  bool get isTemporary => expiresAt != null;

  bool isExpired(DateTime now) => expiresAt != null && !now.isBefore(expiresAt!);

  /// 还能看几天（含今天）：明天 0 点到期是 1 天，今天就到期了是 0
  int daysLeft(DateTime now) {
    final end = expiresAt;
    if (end == null) return 0;
    // 按日期数，用 UTC 构造避开夏令时
    final days = DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return days < 0 ? 0 : days;
  }

  /// 临时看 [days] 天：今天算第 1 天，看到第 [days] 天结束（第 days + 1 天 0 点到期）
  static DateTime expiryFor(int days, DateTime now) => DateTime(now.year, now.month, now.day + days);
}

class CityHit {
  const CityHit({required this.locationId, required this.name, this.adm, this.adm2});
  final String locationId;
  final String name;
  final String? adm;
  final String? adm2;

  factory CityHit.fromJson(Map<String, dynamic> j) =>
      CityHit(locationId: _s(j['location_id']), name: _s(j['name']), adm: j['adm'] as String?, adm2: j['adm2'] as String?);

  /// “广州 · 广东省”；区县显示上级城市
  String get subtitle => [if (adm2 != null && adm2 != name) adm2, if (adm != null && adm != adm2) adm].join(' · ');
}

class Decision {
  const Decision({required this.verdict, required this.label, required this.reason, this.pop, this.hour});
  final String verdict;
  final String label;
  final String reason;
  final int? pop;
  final int? hour;

  factory Decision.fromJson(Map<String, dynamic>? j) => Decision(
        verdict: _s(j?['verdict']),
        label: _s(j?['label']),
        reason: _s(j?['reason']),
        pop: _ni(j?['pop']),
        hour: _ni(j?['hour']),
      );

  /// “该做”的决定（带伞、穿秋裤、早点出门、去跑步），卡片用黄色高亮
  bool get isAction => verdict == 'take' || verdict == 'sun' || verdict == 'yes' || verdict == 'early';
}

/// 气象部门发布的预警：原文照登，不改写
class Warning {
  const Warning({required this.title, required this.text, required this.sender, required this.pubTime, required this.color, required this.typeName});
  final String title;
  final String text;
  final String sender;
  final String pubTime;
  final String color;
  final String typeName;

  /// 一条预警的标识：接口没给 id，用标题（带发布单位和预警种类）加发布时间
  String get key => '$title|$pubTime';

  factory Warning.fromJson(Map<String, dynamic> j) => Warning(
        title: _s(j['title']),
        text: _s(j['text']),
        sender: _s(j['sender']),
        pubTime: _s(j['pub_time']),
        color: _s(j['color']),
        typeName: _s(j['type_name']),
      );
}

class HourItem {
  const HourItem({required this.time, required this.temp, required this.text, this.pop, this.humidity, this.windScale});
  final DateTime time;
  final int temp;
  final String text;

  /// 降水概率 0–100；接口没给是 null
  final int? pop;
  final int? humidity;
  final int? windScale;
}

class DayItem {
  const DayItem({
    required this.date,
    required this.max,
    required this.min,
    required this.text,
    this.textNight,
    this.humidity,
    this.windScale,
    this.uvIndex,
  });
  final DateTime date;
  final int max;
  final int min;
  final String text;
  final String? textNight;
  final int? humidity;
  final int? windScale;
  final int? uvIndex;
}

class WeatherData {
  WeatherData(this.raw)
      : view = Map<String, dynamic>.from(raw['view'] as Map? ?? const {}),
        now = Map<String, dynamic>.from(raw['now'] as Map? ?? const {});

  final Map<String, dynamic> raw;
  final Map<String, dynamic> view;
  final Map<String, dynamic> now;

  int get temp => _i(now['temp']);
  int get feelsLike => _i(now['feels_like']);
  String get text => _s(now['text']);
  int get humidity => _i(now['humidity']);
  String get wind => '${_s(now['wind_dir'])} ${_i(now['wind_scale'])} 级';
  String? get obsTime => now['obs_time'] as String?;

  String get cond => _s(view['cond']);
  String get outfitKey => _s((view['outfit'] as Map?)?['key']);
  String get outfitLabel => _s((view['outfit'] as Map?)?['label']);
  bool get serious => view['serious'] == true;
  String? get quip => view['quip'] as String?;
  String get attribution => _s(raw['attribution']);

  /// 和风要求原样显示的归因内容，见 QWeatherCredit
  List<String> get attributions => _strings(raw['attributions']);

  List<Warning> get seriousWarnings => _list(view['serious_warnings']).map(Warning.fromJson).toList();
  List<Warning> get bannerWarnings => _list(view['banner_warnings']).map(Warning.fromJson).toList();

  Decision decision(String key) => Decision.fromJson((view['decisions'] as Map?)?[key] as Map<String, dynamic>?);

  List<HourItem> get hourly => _list(raw['hourly'])
      .map((h) => HourItem(
            time: DateTime.parse(_s(h['time'])),
            temp: _i(h['temp']),
            text: _s(h['text']),
            pop: _ni(h['pop']),
            humidity: _ni(h['humidity']),
            windScale: _ni(h['wind_scale']),
          ))
      .toList();

  List<DayItem> get daily => _list(raw['daily'])
      .map((d) => DayItem(
            date: DateTime.parse(_s(d['date'])),
            max: _i(d['temp_max']),
            min: _i(d['temp_min']),
            text: _s(d['text_day']),
            textNight: d['text_night'] as String?,
            humidity: _ni(d['humidity']),
            windScale: _ni(d['wind_scale']),
            uvIndex: _ni(d['uv_index']),
          ))
      .toList();

  int? get todayMax => daily.isEmpty ? null : daily.first.max;
  int? get todayMin => daily.isEmpty ? null : daily.first.min;

  Map<String, dynamic>? get air => raw['air'] == null ? null : Map<String, dynamic>.from(raw['air'] as Map);

  /// 今天是节气时给节气的名字（服务端按北京时间算，严肃模式不给），见 avatar_engine 的 SolarTerm
  String? get solarTerm => view['solar_term'] as String?;

  /// 这个天气能解锁图鉴里的哪几项（服务端判断；App 只在常驻城市、临时城市解锁）
  List<String> get dex => _strings(view['dex']);
}

/// 接下来两小时的降水（和风分钟级降水，每 5 分钟一格，只有中国境内有）
class Minutely {
  const Minutely({required this.summary, required this.items, required this.attributions});

  /// 官方的一句描述，比如“25分钟后开始下雨”，原样显示
  final String summary;
  final List<MinuteItem> items;
  final List<String> attributions;

  factory Minutely.fromJson(Map<String, dynamic> j) => Minutely(
        summary: _s(j['summary']),
        items: _list(j['items'])
            .map((m) => MinuteItem(
                  time: DateTime.parse(_s(m['time'])),
                  precip: (m['precip'] is num) ? (m['precip'] as num).toDouble() : double.tryParse('${m['precip']}') ?? 0,
                  snow: m['type'] == 'snow',
                ))
            .toList(),
        attributions: _strings(j['attributions']),
      );

  /// 两小时都不下
  bool get dry => items.every((m) => m.precip <= 0);

  double get peak => items.fold(0.0, (a, m) => m.precip > a ? m.precip : a);
}

class MinuteItem {
  const MinuteItem({required this.time, required this.precip, this.snow = false});
  final DateTime time;

  /// 5 分钟累计降水，毫米
  final double precip;
  final bool snow;
}

/// 全国鬼天气榜的一行
class BoardItem {
  const BoardItem({
    required this.rank,
    required this.locationId,
    required this.name,
    this.adm,
    required this.score,
    required this.reasons,
    required this.tempMax,
    required this.tempMin,
    required this.text,
    required this.cond,
    required this.outfit,
  });

  final int rank;
  final String locationId;
  final String name;
  final String? adm;

  /// 鬼值
  final int score;

  /// 加分的原因（照着官方数据写的），最多 3 条
  final List<String> reasons;
  final int tempMax;
  final int tempMin;
  final String text;
  final String cond;
  final String outfit;

  factory BoardItem.fromJson(Map<String, dynamic> j) => BoardItem(
        rank: _i(j['rank']),
        locationId: _s(j['location_id']),
        name: _s(j['name']),
        adm: j['adm'] as String?,
        score: _i(j['score']),
        reasons: _strings(j['reasons']),
        tempMax: _i(j['temp_max']),
        tempMin: _i(j['temp_min']),
        text: _s(j['text']),
        cond: _s(j['cond']),
        outfit: _s(j['outfit']),
      );
}

class Board {
  const Board({this.date, required this.stale, required this.items, required this.attributions, required this.credit});

  /// 哪天的榜（北京时间）；还没算过是 null
  final String? date;

  /// 今天的还没算出来，给的是之前的
  final bool stale;
  final List<BoardItem> items;
  final List<String> attributions;
  final String credit;

  factory Board.fromJson(Map<String, dynamic> j) => Board(
        date: j['date'] as String?,
        stale: j['stale'] == true,
        items: _list(j['items']).map(BoardItem.fromJson).toList(),
        attributions: _strings(j['attributions']),
        credit: _s(j['credit']),
      );
}

/// 天气图鉴的一条解锁记录：哪一项、哪天、在哪个城市（只有城市名）
class DexUnlock {
  const DexUnlock({required this.key, required this.date, this.city});
  final String key;

  /// yyyy-MM-dd，手机上的日期
  final String date;
  final String? city;

  factory DexUnlock.fromJson(Map<String, dynamic> j) => DexUnlock(key: _s(j['key']), date: _s(j['date']), city: j['city'] as String?);

  Map<String, dynamic> toJson() => {'key': key, 'date': date, if (city != null) 'city': city};
}

/// 投稿页要的：能投哪些天气、三档、字数上限
class QuipMeta {
  const QuipMeta({required this.triggers, required this.levels, required this.maxLength, required this.dailyCap});

  /// (key, 名字)
  final List<(String, String)> triggers;
  final List<String> levels;
  final int maxLength;
  final int dailyCap;

  factory QuipMeta.fromJson(Map<String, dynamic> j) => QuipMeta(
        triggers: [for (final t in _list(j['triggers'])) (_s(t['key']), _s(t['name']))],
        levels: _strings(j['levels']),
        maxLength: _i(j['max_length']),
        dailyCap: _i(j['daily_cap']),
      );
}

/// 我投过的一句吐槽
class QuipSubmission {
  const QuipSubmission({required this.id, required this.triggerName, required this.level, required this.text, required this.status});
  final int id;
  final String triggerName;
  final int level;
  final String text;

  /// approved 上线了 / pending 审核中 / rejected 没通过
  final String status;

  factory QuipSubmission.fromJson(Map<String, dynamic> j) => QuipSubmission(
        id: _i(j['id']),
        triggerName: _s(j['trigger_name']),
        level: _i(j['level']),
        text: _s(j['text']),
        status: _s(j['status']),
      );

  String get statusLabel => switch (status) {
        'approved' => '上线了',
        'rejected' => '没通过',
        _ => '审核中',
      };
}

class Phrase {
  const Phrase({required this.key, required this.text, required this.topic});
  final String key;
  final String text;
  final String topic;

  factory Phrase.fromJson(Map<String, dynamic> j) => Phrase(key: _s(j['key']), text: _s(j['text']), topic: _s(j['topic']));
}

class GroupBrief {
  const GroupBrief({required this.id, required this.name, required this.membersCount});
  final int id;
  final String name;
  final int membersCount;

  factory GroupBrief.fromJson(Map<String, dynamic> j) =>
      GroupBrief(id: _i(j['id']), name: _s(j['name']), membersCount: _i(j['members_count']));
}

class Member {
  const Member({
    required this.id,
    required this.nickname,
    required this.isMe,
    this.city,
    this.remainingToday,
    this.lastAckAt,
    this.weather,
    this.avatarUrl,
    this.avatarPreset,
  });

  final int id;
  final String nickname;
  final bool isMe;
  final String? city;
  final int? remainingToday;
  final String? lastAckAt;
  final Map<String, dynamic>? weather;

  /// TA 导入过“再玩我是狗”的形象时，服务端给的图片地址
  final String? avatarUrl;

  /// TA 挑的预设脸（名字，见 AvatarPreset）；导入了照片形象的照片优先
  final String? avatarPreset;

  factory Member.fromJson(Map<String, dynamic> j) => Member(
        id: _i(j['id']),
        nickname: _s(j['nickname']),
        isMe: j['is_me'] == true,
        city: j['city'] as String?,
        remainingToday: _ni(j['remaining_today']),
        lastAckAt: j['last_ack_at'] as String?,
        weather: j['weather'] == null ? null : Map<String, dynamic>.from(j['weather'] as Map),
        avatarUrl: j['avatar_url'] as String?,
        avatarPreset: j['avatar_preset'] as String?,
      );

  int? get temp => _ni(weather?['temp']);
  String get weatherText => _s(weather?['text']);
  String get cond => _s(weather?['cond']);
  String get outfit => _s(weather?['outfit']);
  String get fact => _s(weather?['fact']);
  String? get alert => weather?['alert'] as String?;
  List<Phrase> get phrases => _list(weather?['phrases']).map(Phrase.fromJson).toList();
  List<String> get attributions => _strings(weather?['attributions']);
}

class GroupDetail {
  const GroupDetail({required this.id, required this.name, required this.inviteCode, required this.isOwner, required this.maxMembers, required this.members});
  final int id;
  final String name;
  final String inviteCode;
  final bool isOwner;
  final int maxMembers;
  final List<Member> members;

  factory GroupDetail.fromJson(Map<String, dynamic> j) => GroupDetail(
        id: _i(j['id']),
        name: _s(j['name']),
        inviteCode: _s(j['invite_code']),
        isOwner: j['is_owner'] == true,
        maxMembers: _i(j['max_members']),
        members: _list(j['members']).map(Member.fromJson).toList(),
      );
}

class SentReminder {
  const SentReminder({required this.id, required this.status, required this.deliverAt, required this.remainingToday});
  final int id;
  final String status; // scheduled / delivered / acked
  final DateTime deliverAt;
  final int remainingToday;

  factory SentReminder.fromJson(Map<String, dynamic> j) => SentReminder(
        id: _i(j['id']),
        status: _s(j['status']),
        deliverAt: DateTime.parse(_s(j['deliver_at'])).toLocal(),
        remainingToday: _i(j['remaining_today']),
      );
}

class InboxItem {
  const InboxItem({required this.id, required this.sender, required this.text, required this.deliveredAt, required this.acked, this.senderId});
  final int id;
  final String sender;
  final int? senderId;
  final String text;
  final DateTime deliveredAt;
  final bool acked;

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
        id: _i(j['id']),
        sender: (j['senders'] is List && (j['senders'] as List).isNotEmpty)
            ? (j['senders'] as List).join('、')
            : (_s((j['sender'] as Map?)?['nickname']).isEmpty ? '一位家人' : _s((j['sender'] as Map?)?['nickname'])),
        senderId: _ni((j['sender'] as Map?)?['id']),
        text: _s(j['text']),
        deliveredAt: DateTime.parse(_s(j['delivered_at'])).toLocal(),
        acked: j['acked'] == true,
      );
}

/// 推送设置（登录后才有，存在服务端：早安播报和预警都按常驻城市在服务端生成）
class PushSettings {
  const PushSettings({
    this.morningOn = true,
    this.weekday = '07:30',
    this.weekend = '09:00',
    this.alertOn = true,
    this.rainOn = true,
  });

  /// 每天早上推一句话天气
  final bool morningOn;

  /// 早安播报的时间，HH:mm；工作日和周末分开
  final String weekday;
  final String weekend;

  /// 黄色及以上预警推一次
  final bool alertOn;

  /// 变天临时提醒：常驻城市一小时内要下雨时推一次（2026-12-01）
  final bool rainOn;

  static bool _bool(dynamic v, bool fallback) => switch (v) {
        bool b => b,
        num n => n != 0,
        String s => s == '1' || s == 'true',
        _ => fallback,
      };

  /// 服务端给的可能是 07:30 或 07:30:00
  static String _hhmm(dynamic v, String fallback) {
    final m = RegExp(r'^(\d{2}):(\d{2})').firstMatch(_s(v));
    return m == null ? fallback : '${m[1]}:${m[2]}';
  }

  factory PushSettings.fromJson(Map<String, dynamic> j) => PushSettings(
        morningOn: _bool(j['morning_push_on'], true),
        weekday: _hhmm(j['morning_push_weekday'], '07:30'),
        weekend: _hhmm(j['morning_push_weekend'], '09:00'),
        alertOn: _bool(j['alert_push_on'], true),
        rainOn: _bool(j['rain_alert_on'], true),
      );

  PushSettings copyWith({bool? morningOn, String? weekday, String? weekend, bool? alertOn, bool? rainOn}) => PushSettings(
        morningOn: morningOn ?? this.morningOn,
        weekday: weekday ?? this.weekday,
        weekend: weekend ?? this.weekend,
        alertOn: alertOn ?? this.alertOn,
        rainOn: rainOn ?? this.rainOn,
      );

  /// 和 [old] 不一样的字段，用接口的字段名
  Map<String, dynamic> changesFrom(PushSettings old) => {
        if (morningOn != old.morningOn) 'morning_push_on': morningOn,
        if (weekday != old.weekday) 'morning_push_weekday': weekday,
        if (weekend != old.weekend) 'morning_push_weekend': weekend,
        if (alertOn != old.alertOn) 'alert_push_on': alertOn,
        if (rainOn != old.rainOn) 'rain_alert_on': rainOn,
      };
}
