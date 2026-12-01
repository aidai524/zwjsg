<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * 能收推送的设备：iOS 的 deviceToken、安卓阿里云移动推送的 deviceId。
 * 同一个设备号只属于一个账号（换账号登录就换过去）；退出登录、注销时删掉。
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
            $table->timestamps();
            $table->unique(['platform', 'token']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('push_devices');
    }
};
