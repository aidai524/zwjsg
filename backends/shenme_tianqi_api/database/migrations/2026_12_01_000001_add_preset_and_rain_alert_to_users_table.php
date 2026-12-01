<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * 2026-12-01：
 * - avatar_preset：挑的哪张预设脸（和“再玩我是狗”同一套 7 张，config/weather.php 的 avatar_presets）；没挑过是 null（呆毛）。
 *   导入了照片形象的，照片优先；群里用预设的只给名字
 * - rain_alert_on：变天临时提醒（常驻城市一小时内要下雨时推一次），默认开
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('avatar_preset', 16)->nullable();
            $table->boolean('rain_alert_on')->default(true);
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn(['avatar_preset', 'rain_alert_on']);
        });
    }
};
