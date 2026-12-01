<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * 预警推送记录：同一条预警只给同一个人推一次。记下颜色，是为了预警更新（换了编号）时比一比：
 * 升级了（黄 → 橙）才再推，颜色没变、降级了不推。只用来去重，30 天后删（alerts:prune）。
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('alert_pushes', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('location_id', 32);
            $table->string('warning_id', 64); // 和风预警的 id
            $table->string('color', 16);      // Yellow / Orange / Red ……
            $table->timestamps();

            $table->unique(['user_id', 'warning_id']);
            $table->index('created_at');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('alert_pushes');
    }
};
