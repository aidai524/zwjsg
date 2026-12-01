<?php

namespace Series\Auth\Aliyun;

/**
 * 阿里云 OpenAPI 的 V3 签名（ACS3-HMAC-SHA256），短信（Dysmsapi）和移动推送（CloudPush）共用。
 * 不引入阿里云 SDK：按官方文档自己算（测试里对过文档的示例）。
 */
final class AcsV3Signer
{
    public const ALGORITHM = 'ACS3-HMAC-SHA256';

    /**
     * 算出要带的请求头（含 Authorization）。
     * 规范请求 = 方法、URI、排好序的查询参数、排好序的请求头、签名头列表、请求体的 SHA256，用换行连起来；
     * 待签字符串 = 算法名 + 换行 + 规范请求的 SHA256；签名 = 用 AccessKeySecret 做 HMAC-SHA256。
     */
    public static function sign(
        string $method, string $host, string $action, string $version, array $query, string $body,
        string $keyId, string $secret, string $date, string $nonce,
    ): array {
        $headers = [
            'host' => $host,
            'x-acs-action' => $action,
            'x-acs-content-sha256' => hash('sha256', $body),
            'x-acs-date' => $date,
            'x-acs-signature-nonce' => $nonce,
            'x-acs-version' => $version,
        ];
        ksort($headers, SORT_STRING);
        $canonicalHeaders = '';
        foreach ($headers as $name => $value) {
            $canonicalHeaders .= $name.':'.trim($value)."\n";
        }
        $signedHeaders = implode(';', array_keys($headers));
        $canonical = implode("\n", [
            strtoupper($method), '/', self::canonicalQuery($query), $canonicalHeaders, $signedHeaders, $headers['x-acs-content-sha256'],
        ]);
        $signature = hash_hmac('sha256', self::ALGORITHM."\n".hash('sha256', $canonical), $secret);
        $headers['Authorization'] = self::ALGORITHM." Credential={$keyId},SignedHeaders={$signedHeaders},Signature={$signature}";

        return $headers;
    }

    /** 查询参数按名字排序，名字和值都按 RFC 3986 编码（空格是 %20） */
    public static function canonicalQuery(array $query): string
    {
        ksort($query, SORT_STRING);

        return implode('&', array_map(
            fn ($name, $value) => rawurlencode((string) $name).'='.rawurlencode((string) $value),
            array_keys($query),
            $query,
        ));
    }
}
