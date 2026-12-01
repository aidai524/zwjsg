<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * 吐槽文案库（2026-12-01 从 config/quips.php 搬进数据库，管理后台能加、能改、能下线，不用发版）。
 * 文案一律人工撰写（我们写的，或者用户投稿、后台审核通过的），不用 AI 生成。
 * 建表时把 config/quips.php 的首批文案导进来；以后改文案在后台改，不再改那个文件。
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('quips', function (Blueprint $table) {
            $table->id();
            $table->string('trigger', 24);                     // 触发条件：hot / light_rain / humid ...（config/weather.php 的 quip_triggers）
            $table->unsignedTinyInteger('level');               // 0 正经 / 1 损友 / 2 毒舌
            $table->string('text', 64);
            $table->string('adm', 64)->nullable();              // 只在这个省份出（可选），比如回南天的梗
            $table->string('source', 8)->default('staff');      // staff 我们写的 / user 用户投稿
            $table->foreignId('user_id')->nullable()->constrained()->nullOnDelete(); // 投稿人；注销后文案留下，人不留
            $table->string('status', 10)->default('approved');  // approved 在用 / pending 待审核 / rejected 没通过
            $table->timestamp('reviewed_at')->nullable();
            $table->timestamps();

            $table->index(['trigger', 'level', 'status']);
            $table->index(['user_id', 'created_at']);
        });

        $now = now();
        $rows = [];
        foreach (config('quips', []) as $trigger => $levels) {
            foreach ($levels as $level => $lines) {
                foreach ($lines as $text) {
                    $rows[] = [
                        'trigger' => $trigger, 'level' => $level, 'text' => $text,
                        'source' => 'staff', 'status' => 'approved', 'created_at' => $now, 'updated_at' => $now,
                    ];
                }
            }
        }
        foreach (array_chunk($rows, 200) as $chunk) {
            DB::table('quips')->insert($chunk);
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('quips');
    }
};
