<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * 能收推送的手机：iOS 的 deviceToken、安卓阿里云移动推送的 deviceId。一个人可以有几台手机。
 * 同一个设备号只属于一个账号（换账号登录就换过去）；退出登录、注销时删掉，苹果说作废了也删掉。
 * 原来 users.push_token 只能存一个、也一直没用上，去掉。
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('push_devices', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('platform', 10);
            $table->string('token');
            $table->string('app_version', 20)->nullable();
            // updated_at：最近一次登记（登录了的人每次打开 App 登记一次）
            $table->timestamps();
            $table->unique(['platform', 'token']);
        });

        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn('push_token');
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('push_token')->nullable();
        });
        Schema::dropIfExists('push_devices');
    }
};
