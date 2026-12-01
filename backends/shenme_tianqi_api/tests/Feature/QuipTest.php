<?php

namespace Tests\Feature;

use App\Models\Quip;
use App\Models\User;
use App\Services\QuipPicker;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class QuipTest extends TestCase
{
    use RefreshDatabase;

    public function test_first_batch_from_config_is_imported_when_the_table_is_created(): void
    {
        $count = collect(config('quips'))->flatten()->count();
        $this->assertGreaterThan(80, $count);
        $this->assertSame($count, Quip::approved()->where('source', 'staff')->count());
    }

    public function test_picker_uses_only_approved_lines_and_province_lines_where_they_belong(): void
    {
        Quip::query()->delete();
        Quip::create(['trigger' => 'humid', 'level' => 1, 'text' => '全国都能看到的', 'status' => Quip::APPROVED]);
        Quip::create(['trigger' => 'humid', 'level' => 1, 'text' => '还没审核的', 'status' => Quip::PENDING]);
        Quip::create(['trigger' => 'humid', 'level' => 2, 'text' => '只在广东的', 'adm' => '广东省', 'status' => Quip::APPROVED]);

        $picker = app(QuipPicker::class);
        $this->assertSame('全国都能看到的', $picker->pick('humid', 1, 'a'));
        // 毒舌档在别的省份没有句子：退回损友档
        $this->assertSame('全国都能看到的', $picker->pick('humid', 2, 'b', '福建省'));
        $this->assertSame('只在广东的', $picker->pick('humid', 2, 'c', '广东省'));
        $this->assertNull($picker->pick('snow', 1, 'd'));

        // 后台改了文案马上生效（缓存版本号跟着换）
        Quip::create(['trigger' => 'snow', 'level' => 1, 'text' => '新写的', 'status' => Quip::APPROVED]);
        $this->assertSame('新写的', $picker->pick('snow', 1, 'e'));
    }

    public function test_submissions_go_to_review_with_daily_cap_and_rules(): void
    {
        $this->getJson('/api/v1/quips/meta')->assertOk()
            ->assertJsonPath('data.max_length', 30)
            ->assertJsonPath('data.triggers.0.key', 'hot');
        $user = User::factory()->create();
        $this->postJson('/api/v1/quips/submissions', ['trigger' => 'hot', 'level' => 1, 'text' => 'x'])->assertUnauthorized();

        $this->actingAs($user)->postJson('/api/v1/quips/submissions', ['trigger' => 'hot', 'level' => 1, 'text' => '  热到  怀疑人生 '])
            ->assertCreated()->assertJsonPath('data.status', 'pending')->assertJsonPath('data.text', '热到 怀疑人生');
        $this->assertFalse(Quip::approved()->where('text', '热到 怀疑人生')->exists());

        $this->actingAs($user)->postJson('/api/v1/quips/submissions', ['trigger' => 'hot', 'level' => 1, 'text' => '热到 怀疑人生'])->assertStatus(422);
        $this->actingAs($user)->postJson('/api/v1/quips/submissions', ['trigger' => 'hot', 'level' => 1, 'text' => str_repeat('热', 31)])->assertStatus(422);
        $this->actingAs($user)->postJson('/api/v1/quips/submissions', ['trigger' => 'rainbow', 'level' => 1, 'text' => '彩虹'])->assertStatus(422);
        $this->actingAs($user)->postJson('/api/v1/quips/submissions', ['trigger' => 'hot', 'level' => 3, 'text' => '三档'])->assertStatus(422);

        for ($i = 2; $i <= 10; $i++) {
            $this->actingAs($user)->postJson('/api/v1/quips/submissions', ['trigger' => 'cold', 'level' => 0, 'text' => "第 {$i} 条"])->assertCreated();
        }
        $this->actingAs($user)->postJson('/api/v1/quips/submissions', ['trigger' => 'cold', 'level' => 0, 'text' => '第 11 条'])->assertStatus(429);

        $this->actingAs($user)->getJson('/api/v1/quips/submissions')->assertOk()->assertJsonCount(10, 'data')
            ->assertJsonPath('data.0.text', '第 10 条')->assertJsonPath('data.0.trigger_name', '冷');

        // 注销后：审核过的文案留下，投稿人不留
        Quip::where('text', '第 2 条')->update(['status' => Quip::APPROVED]);
        $user->delete();
        $this->assertNull(Quip::where('text', '第 2 条')->value('user_id'));
    }
}
