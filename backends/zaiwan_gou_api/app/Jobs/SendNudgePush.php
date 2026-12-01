<?php

namespace App\Jobs;

use App\Models\Nudge;
use App\Services\PushService;
use Illuminate\Foundation\Bus\Dispatchable;
use Series\Push\PushMessage;

/**
 * 汪一下的推送：发完请求、回了响应以后再推（dispatchAfterResponse），不让发的人等。
 * 对方关掉了汪一下的不推（记下了也不给看，发的人看不出区别）。推送里只有昵称和群名，没有狗度。
 */
class SendNudgePush
{
    use Dispatchable;

    public function __construct(public int $nudgeId) {}

    public function handle(PushService $push): void
    {
        $nudge = Nudge::with(['sender', 'recipient', 'group'])->find($this->nudgeId);
        if (! $nudge || $nudge->suppressed || ! $nudge->recipient || ! $nudge->group) {
            return;
        }
        $push->toUser($nudge->recipient, self::message($nudge));
    }

    public static function message(Nudge $nudge): PushMessage
    {
        return new PushMessage(
            title: '汪！'.$nudge->sender->displayName().'叫你放下手机',
            body: "来自「{$nudge->group->name}」，点开看看谁在汪你",
            data: ['type' => 'nudge', 'group_id' => $nudge->dog_group_id],
            channel: 'nudge',
            // 同一个人连着汪，通知栏只留最新一条
            collapseKey: "nudge-{$nudge->sender_id}",
        );
    }
}
