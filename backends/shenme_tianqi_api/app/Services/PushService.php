<?php

namespace App\Services;

use App\Models\User;
use Closure;
use Series\Push\Pusher;
use Series\Push\PushMessage;
use Series\Push\PushResult;

/**
 * 给一个人登记过的所有手机发推送（共用包 zwjsg/series-push 按平台选驱动，见 config/push.php；和“再玩我是狗”同一套）。
 * 苹果说设备号作废了（卸载了、换了证书）就从数据库删掉。阿里云推送的接口不会说设备号作废（卸载了也照样回成功），
 * 安卓的设备号在退出登录、注销、换账号登录时删。没登记手机的人什么都不发。
 */
class PushService
{
    /** @var array<string, Pusher> */
    private array $cache = [];

    /** @param Closure(string): Pusher $pushers 按平台（ios / android）给驱动 */
    public function __construct(private Closure $pushers) {}

    /** 返回发出去几条（几台手机） */
    public function toUser(User $user, PushMessage $message): int
    {
        $sent = 0;
        foreach ($user->pushDevices()->get() as $device) {
            $pusher = $this->cache[$device->platform] ??= ($this->pushers)($device->platform);
            $result = $pusher->send($device->token, $message);
            if ($result === PushResult::InvalidToken) {
                $device->delete();
            } elseif ($result === PushResult::Sent) {
                $sent++;
            }
        }

        return $sent;
    }
}
