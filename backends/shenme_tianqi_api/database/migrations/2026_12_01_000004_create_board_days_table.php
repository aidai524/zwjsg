<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * 全国鬼天气榜（2026-12-01）：每天早上给榜单里的城市打一次“鬼值”（weather:board），每个城市一行；
 * 前 10 名有 rank。留着前一天的最高温，算“比昨天骤升骤降”
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('board_days', function (Blueprint $table) {
            $table->id();
            $table->string('date', 10);                 // 北京时间的日期
            $table->string('location_id', 32);
            $table->string('name', 64);
            $table->string('adm', 64)->nullable();
            $table->unsignedSmallInteger('score');
            $table->unsignedTinyInteger('rank')->nullable(); // 前几名才有
            $table->json('reasons');                    // 加分的原因，按分数从高到低：“一天温差 16°”“暴雨橙色预警”……
            $table->smallInteger('temp_max');
            $table->smallInteger('temp_min');
            $table->string('text', 32);                 // 实况天气现象（官方文字）
            $table->string('cond', 16);                 // 形象状态（和首页一样，App 按它画形象）
            $table->string('outfit', 16);
            $table->json('attributions');               // 和风要求原样显示的来源
            $table->timestamps();

            $table->unique(['date', 'location_id']);
            $table->index(['date', 'rank']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('board_days');
    }
};
