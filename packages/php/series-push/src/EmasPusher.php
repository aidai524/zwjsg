<?php

namespace Series\Push;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Series\Auth\Aliyun\AcsV3Signer;

/**
 * 安卓：阿里云移动推送（EMAS Push）的 Push 接口（API 版本 2016-08-01），按设备号（deviceId）发通知。
 * 签名和短信一样用 V3（[AcsV3Signer]），不引入阿里云 SDK。AccessKey 建议用只给移动推送权限的子账号，只放在服务器的 .env。
 * 小米、华为、OPPO、vivo、荣耀的厂商通道要 App 里接好对应 SDK、在阿里云控制台填好各家的密钥以后才走；
 * 没接的时候只走阿里云自己的通道（App 在后台活着时才收得到）。
 */
final class EmasPusher implements Pusher
{
    public const VERSION = '2016-08-01';

    public function __construct(
        private ?string $accessKeyId,
        private ?string $accessKeySecret,
        private ?string $appKey,
        private string $endpoint = 'cloudpush.aliyuncs.com',
        private int $timeoutSeconds = 10,
    ) {}

    public function send(string $token, PushMessage $message): PushResult
    {
        if (blank($this->accessKeyId) || blank($this->accessKeySecret) || blank($this->appKey)) {
            Log::error('[push] 阿里云移动推送缺配置：ALIYUN_PUSH_ACCESS_KEY_ID / SECRET / APP_KEY');

            return PushResult::Failed;
        }
        $query = self::query($this->appKey, $token, $message, time());
        $headers = AcsV3Signer::sign(
            'POST', $this->endpoint, 'Push', self::VERSION, $query, '',
            $this->accessKeyId, $this->accessKeySecret, gmdate('Y-m-d\TH:i:s\Z'), bin2hex(random_bytes(16)),
        );
        unset($headers['host']);

        try {
            $response = Http::withHeaders($headers)
                ->timeout($this->timeoutSeconds)
                ->send('POST', "https://{$this->endpoint}/?".AcsV3Signer::canonicalQuery($query));
        } catch (ConnectionException $e) {
            Log::warning('[push] 连不上阿里云移动推送', ['error' => $e->getMessage()]);

            return PushResult::Failed;
        }

        if ($response->successful() && filled($response->json('MessageId'))) {
            return PushResult::Sent;
        }
        Log::warning('[push] 阿里云移动推送没发出去', [
            'code' => $response->json('Code') ?? 'HTTP '.$response->status(),
            'message' => $response->json('Message'),
            'request_id' => $response->json('RequestId'),
            'device' => '…'.substr($token, -6),
        ]);

        return PushResult::Failed;
    }

    /**
     * Push 接口的参数：给一个设备发通知，App 不在线时先存着，过期不发；点开打开 App。
     * [PushMessage::$collapseKey] 换成通知的 NotifyId（相同的新通知盖掉旧的），和 iOS 的 apns-collapse-id 一个意思
     */
    public static function query(string $appKey, string $deviceId, PushMessage $message, int $now): array
    {
        return array_filter([
            'AppKey' => $appKey,
            'PushType' => 'NOTICE',
            'DeviceType' => 'ANDROID',
            'Target' => 'DEVICE',
            'TargetValue' => $deviceId,
            'Title' => $message->title,
            'Body' => $message->body,
            'AndroidNotificationChannel' => $message->channel,
            'AndroidNotificationNotifyId' => $message->collapseKey !== null ? (string) self::notifyId($message->collapseKey) : null,
            'AndroidOpenType' => 'APPLICATION',
            'AndroidExtParameters' => $message->data ? json_encode($message->data, JSON_UNESCAPED_UNICODE) : null,
            'StoreOffline' => 'true',
            'ExpireTime' => gmdate('Y-m-d\TH:i:s\Z', $now + $message->ttlSeconds),
        ], fn ($v) => $v !== null);
    }

    /** NotifyId 是 32 位正整数：同一个 collapseKey 每次算出来都一样 */
    public static function notifyId(string $collapseKey): int
    {
        return crc32($collapseKey) & 0x7FFFFFFF;
    }
}
