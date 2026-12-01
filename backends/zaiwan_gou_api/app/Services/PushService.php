<?php

namespace App\Services;

use App\Models\User;
use Closure;
use Series\Push\PushMessage;
use Series\Push\Pusher;
use Series\Push\PushResult;

/**
 * 给一个人的所有设备发推送（共用包 zwjsg/series-push 按平台选驱动，见 config/push.php）。
 * 苹果说设备号作废了（卸载、换了证书）就从数据库删掉。
 */
class PushService
{
    /** @var array<string, Pusher> */
    private array $cache = [];

    /** @param Closure(string): Pusher $pushers 按平台（ios / android）给驱动 */
    public function __construct(private Closure $pushers) {}

    /** 返回发出去几条 */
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
