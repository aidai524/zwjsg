<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AnalyticsEvent;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * 匿名使用统计（2026-12-01，和“再玩我是狗”同一套做法）：不用登录，App 每次打开时把最近几天每天的事件次数交上来（同一天交多次只留最大的那次）。
 * 安装号是手机上随机生成的，存的是加了盐的哈希；不跟账号关联，不收城市、位置和天气。
 * 用户在设置里关掉统计时，App 调 destroy 把这台手机交过的都删掉。
 */
class AnalyticsController extends Controller
{
    /** 只收这几种：打开 App、做完引导（选好城市）、点开决策卡看依据、晒了卡片（天气卡、对比卡、明信片）、点推送进来、看了全国鬼天气榜 */
    public const EVENTS = ['open', 'onboarded', 'card_opened', 'card_shared', 'push_opened', 'board_opened'];

    /** 最多补交多少天 */
    public const MAX_DAYS = 14;

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'install_id' => ['required', 'uuid'],
            'platform' => ['required', Rule::in(['ios', 'android'])],
            'days' => ['required', 'array', 'max:'.self::MAX_DAYS],
            'days.*.date' => ['required', 'date_format:Y-m-d'],
            'days.*.events' => ['required', 'array'],
            'days.*.events.*' => ['integer', 'min:0', 'max:1000'],
        ]);
        $install = self::hash($data['install_id']);
        // 手机和服务器差一个时区，前后各放一天
        $earliest = now()->subDays(self::MAX_DAYS + 1)->toDateString();
        $latest = now()->addDay()->toDateString();

        foreach ($data['days'] as $day) {
            if ($day['date'] < $earliest || $day['date'] > $latest) {
                continue;
            }
            foreach ($day['events'] as $event => $count) {
                if (! in_array($event, self::EVENTS, true) || $count < 1) {
                    continue;
                }
                $row = AnalyticsEvent::firstOrNew(['date' => $day['date'], 'install' => $install, 'event' => $event]);
                $row->platform = $data['platform'];
                $row->count = max((int) $row->count, (int) $count);
                $row->save();
            }
        }

        return response()->json(['ok' => true]);
    }

    public function destroy(Request $request): JsonResponse
    {
        $data = $request->validate(['install_id' => ['required', 'uuid']]);
        $deleted = AnalyticsEvent::where('install', self::hash($data['install_id']))->delete();

        return response()->json(['deleted' => $deleted]);
    }

    /** 安装号不直接存：用 APP_KEY 做盐的 HMAC，数据库泄露了也对不回手机 */
    public static function hash(string $installId): string
    {
        return hash_hmac('sha256', strtolower($installId), (string) config('app.key'));
    }
}
