<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** 匿名使用统计的一行：某台手机某天某种事件几次。install 是安装号加盐的哈希，不跟账号关联 */
class AnalyticsEvent extends Model
{
    protected $fillable = ['date', 'install', 'platform', 'event', 'count'];

    /** date 不做日期转换，就存 Y-m-d 字符串：转换会带上 00:00:00，SQLite 上按日期查会对不上 */
    protected function casts(): array
    {
        return ['count' => 'integer'];
    }
}
