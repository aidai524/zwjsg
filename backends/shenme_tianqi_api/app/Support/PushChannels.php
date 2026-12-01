<?php

namespace App\Support;

/**
 * 推送的种类：安卓的通知渠道 id（App 的 PushPlugin.kt 建好的那几个，Flutter 测试会对一遍），
 * 也是 iOS 通知的分组（thread-id）。点开推送时 App 按数据里的 type 打开对应的页面。
 */
final class PushChannels
{
    /** 早安播报：点开看常驻城市 */
    public const MORNING = 'morning';

    /** 黄色及以上预警：点开看那个城市（严肃模式） */
    public const ALERT = 'alert';

    /** 关心群的提醒和“收到 ♥”回执：点开看收到的提醒、或者那个群 */
    public const CARE = 'care';

    /** 变天临时提醒（一小时内要下雨、下雪）：点开看常驻城市。和官方预警分开，能单独关 */
    public const RAIN = 'rain';

    public const ALL = [self::MORNING, self::ALERT, self::CARE, self::RAIN];
}
