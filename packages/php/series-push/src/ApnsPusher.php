<?php

namespace Series\Push;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

/**
 * iOS：直连苹果推送（APNs），HTTP/2 + 令牌认证（.p8 密钥签 ES256 的 JWT）。不用第三方 SDK。
 * 密钥在苹果开发者后台“Certificates, Identifiers & Profiles › Keys”里建（勾 Apple Push Notifications service），
 * 只放在服务器上（APNS_KEY_PATH 指向 .p8 文件），不进仓库。
 */
final class ApnsPusher implements Pusher
{
    public function __construct(
        private ?string $keyId,
        private ?string $teamId,
        private ?string $bundleId,
        private ?string $keyPath,
        private bool $sandbox = false,
        private int $timeoutSeconds = 10,
    ) {}

    public function send(string $token, PushMessage $message): PushResult
    {
        if (blank($this->keyId) || blank($this->teamId) || blank($this->bundleId) || blank($this->keyPath) || ! is_readable($this->keyPath)) {
            Log::error('[push] APNs 缺配置：APNS_KEY_ID / APNS_TEAM_ID / APNS_BUNDLE_ID / APNS_KEY_PATH');

            return PushResult::Failed;
        }
        $host = $this->sandbox ? 'api.sandbox.push.apple.com' : 'api.push.apple.com';
        $headers = [
            'authorization' => 'bearer '.$this->jwt(),
            'apns-topic' => $this->bundleId,
            'apns-push-type' => 'alert',
            'apns-priority' => '10',
            'apns-expiration' => (string) (time() + $message->ttlSeconds),
        ];
        if ($message->collapseKey !== null) {
            $headers['apns-collapse-id'] = substr($message->collapseKey, 0, 64);
        }

        try {
            $response = Http::withOptions(['version' => 2.0])
                ->withHeaders($headers)
                ->timeout($this->timeoutSeconds)
                ->withBody(json_encode(self::payload($message), JSON_UNESCAPED_UNICODE), 'application/json')
                ->post("https://{$host}/3/device/{$token}");
        } catch (ConnectionException $e) {
            Log::warning('[push] 连不上 APNs', ['error' => $e->getMessage()]);

            return PushResult::Failed;
        }

        if ($response->successful()) {
            return PushResult::Sent;
        }
        $reason = $response->json('reason');
        if ($response->status() === 410 || in_array($reason, ['BadDeviceToken', 'Unregistered', 'DeviceTokenNotForTopic'], true)) {
            return PushResult::InvalidToken;
        }
        Log::warning('[push] APNs 没发出去', ['status' => $response->status(), 'reason' => $reason, 'device' => '…'.substr($token, -6)]);

        return PushResult::Failed;
    }

    /** APNs 要的 JSON：aps 里放标题、正文、声音；App 用的数据放在外面 */
    public static function payload(PushMessage $message): array
    {
        return [
            'aps' => [
                'alert' => ['title' => $message->title, 'body' => $message->body],
                'sound' => 'default',
                'thread-id' => $message->channel,
            ],
        ] + $message->data;
    }

    /** 苹果要求 20–60 分钟之间换一次令牌：缓存 50 分钟 */
    private function jwt(): string
    {
        return Cache::remember("apns-jwt:{$this->teamId}:{$this->keyId}", 50 * 60, fn () => self::makeJwt(
            $this->keyId, $this->teamId, (string) file_get_contents($this->keyPath), time(),
        ));
    }

    /** ES256 的 JWT：头 {alg, kid}，内容 {iss, iat}；OpenSSL 给的 DER 签名换成 JOSE 要的 64 字节 R||S */
    public static function makeJwt(string $keyId, string $teamId, string $privateKeyPem, int $issuedAt): string
    {
        $b64 = fn (string $raw) => rtrim(strtr(base64_encode($raw), '+/', '-_'), '=');
        $input = $b64(json_encode(['alg' => 'ES256', 'kid' => $keyId])).'.'.$b64(json_encode(['iss' => $teamId, 'iat' => $issuedAt]));
        $key = openssl_pkey_get_private($privateKeyPem);
        if ($key === false || ! openssl_sign($input, $der, $key, OPENSSL_ALGO_SHA256)) {
            throw new \RuntimeException('APNs 密钥读不了，检查 APNS_KEY_PATH 指向的 .p8 文件');
        }

        return $input.'.'.$b64(self::derToRaw($der));
    }

    /** DER 编码的 ECDSA 签名（SEQUENCE { INTEGER r, INTEGER s }）→ 各 32 字节拼起来 */
    public static function derToRaw(string $der): string
    {
        $offset = 2;
        if (ord($der[1]) & 0x80) {
            $offset += ord($der[1]) & 0x7F;
        }
        $parts = [];
        for ($i = 0; $i < 2; $i++) {
            $length = ord($der[$offset + 1]);
            $int = substr($der, $offset + 2, $length);
            $parts[] = str_pad(ltrim($int, "\x00"), 32, "\x00", STR_PAD_LEFT);
            $offset += 2 + $length;
        }

        return $parts[0].$parts[1];
    }
}
