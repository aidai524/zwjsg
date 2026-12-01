/// 点开一条推送要去哪（后端推送数据里的 type，见后端 App\Support\PushChannels）：
/// - morning（早安播报）、alert（预警）、rain_soon（变天提醒）：首页翻到那个城市，预警的全文在严肃模式里
/// - care_reminder（家人的提醒）：关心群“收到的”
/// - care_ack（“收到 ♥”回执）：那个群
class PushTarget {
  const PushTarget(this.path, {this.locationId});

  /// 先回首页，再打开这一页（返回时回到首页）；是首页时就只回首页
  final String path;

  /// 首页要翻到的城市（关注的城市里没有它就停在原来的城市）
  final String? locationId;

  static PushTarget? from(Map<String, String> data) {
    switch (data['type']) {
      case 'morning':
      case 'alert':
      case 'rain_soon':
        final id = data['location_id'];
        return PushTarget('/', locationId: id == null || id.isEmpty ? null : id);
      case 'care_reminder':
        return const PushTarget('/care?tab=inbox');
      case 'care_ack':
        final group = int.tryParse(data['care_group_id'] ?? '');
        return PushTarget(group == null ? '/care' : '/care/$group');
      default:
        return null;
    }
  }

  @override
  bool operator ==(Object other) => other is PushTarget && other.path == path && other.locationId == locationId;

  @override
  int get hashCode => Object.hash(path, locationId);

  @override
  String toString() => 'PushTarget($path, $locationId)';
}
