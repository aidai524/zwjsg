<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * 匿名使用统计：每台装了 App 的手机（随机生成的安装号，存的是加了盐的哈希）每天每种事件一行，记次数。
 * 不跟账号关联，不记 App 名称和使用时长；留一年多（analytics:prune 每天清）。
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('analytics_events', function (Blueprint $table) {
            $table->id();
            $table->date('date');
            $table->char('install', 64);
            $table->string('platform', 10);
            $table->string('event', 32);
            $table->unsignedInteger('count')->default(1);
            $table->timestamps();
            $table->unique(['date', 'install', 'event']);
            $table->index(['event', 'date']);
            $table->index('install');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('analytics_events');
    }
};
