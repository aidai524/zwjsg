<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** 能收推送的手机：platform 是 ios / android，token 是 iOS 的 deviceToken 或安卓阿里云推送的 deviceId */
class PushDevice extends Model
{
    public const PLATFORMS = ['ios', 'android'];

    protected $fillable = ['user_id', 'platform', 'token', 'app_version'];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
