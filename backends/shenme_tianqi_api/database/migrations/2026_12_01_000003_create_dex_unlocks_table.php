<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * 天气图鉴的解锁记录（2026-12-01）：哪天在哪个城市第一次遇到。App 先记在手机上，登录后传上来，换手机能找回。
 * 只有城市名，不存定位
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('dex_unlocks', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('key', 24);       // config/weather.php 的 dex
            $table->string('date', 10);      // 解锁那天（用户本地日期）
            $table->string('city', 64)->nullable();
            $table->timestamps();

            $table->unique(['user_id', 'key']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('dex_unlocks');
    }
};
