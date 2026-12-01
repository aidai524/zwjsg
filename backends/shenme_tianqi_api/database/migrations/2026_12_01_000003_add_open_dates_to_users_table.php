<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * 早安播报的“不打扰”：连续 7 天没打开 App 的人，早安播报改成每周一次。
 * - last_opened_on：最近一次打开 App 的日期（用户本地日期，只记日期，不记几点、不记次数）
 * - morning_sent_on：最近一次推早安播报的日期（用户本地日期）：一天最多推一次，每周一次也按它算
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->date('last_opened_on')->nullable()->after('alert_push_on');
            $table->date('morning_sent_on')->nullable()->after('last_opened_on');
        });

        // 已有的账号从上线这天算起，不然一上线所有人都成了“很久没打开”
        DB::table('users')->update(['last_opened_on' => now('Asia/Shanghai')->toDateString()]);
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn(['last_opened_on', 'morning_sent_on']);
        });
    }
};
