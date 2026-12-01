import DeviceActivity
import Foundation
import WidgetKit

/// 系统在后台调起的监控扩展：每天 0 点开始新的统计周期，选中的 App 用量到阈值时通知。
/// 两类统计周期：
/// - `.daily`：狗度阶段，只记下到了第几阶段；阈值由主 App 传进来（Flutter 按 dog_meter.dart 的规则算）。
///   用户分别选了短视频、游戏、聊天办公的 App 的话，同一个周期里还记每类到了哪个时长档（判定犬种用）
/// - `lock.<id>`：单个 App 限时，用满了就挡住那些 App、狗版的你打来电话（响铃的通知），0 点解开
final class ScreenTimeMonitor: DeviceActivityMonitor {
  override func intervalDidStart(for activity: DeviceActivityName) {
    super.intervalDidStart(for: activity)
    if activity == .daily {
      ScreenTimeStore.startDayIfNeeded()
      // 先记一条阶段 0：这一天在统计，一个阈值都没到就是做人的一天
      ScreenTimeStore.recordStage(0)
      ScreenTimeStore.append("统计周期开始")
      // 新的一天：桌面小组件变回人
      WidgetCenter.shared.reloadTimelines(ofKind: GouWidgetShared.kind)
    } else if let id = ScreenTimeStore.lockId(of: activity) {
      // 新的一天解锁。刚开始监控时如果已经因为补算今天的用量锁上了，就别解开
      if !ScreenTimeStore.isLockedToday(id) { LockShield.clear(id) }
    }
  }

  override func intervalDidEnd(for activity: DeviceActivityName) {
    super.intervalDidEnd(for: activity)
    if activity == .daily {
      ScreenTimeStore.append("统计周期结束，今天到了阶段 \(ScreenTimeStore.stageToday)")
    } else if let id = ScreenTimeStore.lockId(of: activity) {
      // 0 点前也解一次，免得 0 点那一刻手机关着、第二天还锁着
      LockShield.clear(id)
      ScreenTimeStore.setGraceActive(id, false)
      ScreenTimeStore.append("时间锁 \(id.prefix(4))：一天结束，解锁")
    }
  }

  override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
    super.eventDidReachThreshold(event, activity: activity)
    if activity == .daily {
      // 按类别判定犬种：某类（短视频、游戏、聊天办公）用到了一个时长档
      if let category = ScreenTimeStore.categoryEvent(of: event) {
        ScreenTimeStore.recordCategory(category.kind, category.minutes)
        return
      }
      guard let stage = ScreenTimeStore.stage(of: event) else { return }
      ScreenTimeStore.recordStage(stage)
      let thresholds = ScreenTimeStore.thresholds
      let minutes = thresholds.indices.contains(stage - 1) ? "（\(thresholds[stage - 1]) 分钟）" : ""
      ScreenTimeStore.append("到达阶段 \(stage)\(minutes)")
      // 桌面小组件马上换成新阶段的样子
      WidgetCenter.shared.reloadTimelines(ofKind: GouWidgetShared.kind)
    } else if let id = ScreenTimeStore.lockId(of: activity), let lock = ScreenTimeStore.lock(id) {
      // 正在“再玩 10 分钟”的时候不打断，等那几分钟用满再挡
      guard !ScreenTimeStore.isGraceActive(id) else { return }
      LockShield.apply(lock)
      ring(lock)
      ScreenTimeStore.append("限时 \(id.prefix(4))：用满 \(lock.minutes) 分钟，来电")
    } else if let id = ScreenTimeStore.graceLockId(of: activity), let lock = ScreenTimeStore.lock(id) {
      ScreenTimeStore.setGraceActive(id, false)
      LockShield.apply(lock)
      ring(lock)
      ScreenTimeStore.append("限时 \(id.prefix(4))：再玩的 \(ScreenTimeStore.snoozeMinutes) 分钟用完，再来电")
      DeviceActivityCenter().stopMonitoring([activity])
    }
  }

  /// 狗版的你打来电话：记下有一通来电（10 分钟内打开 App 就是响铃的来电界面），再发一条带铃声的通知。
  /// 今天拒接过就不打了，屏蔽页上写着“今天锁死了”
  private func ring(_ lock: AppLockRecord) {
    guard !ScreenTimeStore.isDeclinedToday(lock.id) else { return }
    ScreenTimeStore.recordCall(lock.id, answered: false)
    CallNotice.ring(lock)
  }
}
