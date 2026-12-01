<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class DexTest extends TestCase
{
    use RefreshDatabase;

    public function test_sync_keeps_the_earliest_unlock_and_lists_mine_only(): void
    {
        $me = User::factory()->create();
        $other = User::factory()->create();
        $this->getJson('/api/v1/me/dex')->assertUnauthorized();

        $this->actingAs($me)->putJson('/api/v1/me/dex', ['items' => [
            ['key' => 'first_snow', 'date' => '2026-11-20', 'city' => '北京'],
            ['key' => 'heat', 'date' => '2026-07-01', 'city' => '广州'],
        ]])->assertOk()->assertJsonCount(2, 'data')->assertJsonPath('data.0.key', 'heat');

        // 换手机后再传一次：更早的那天留下，更晚的不覆盖
        $this->actingAs($me)->putJson('/api/v1/me/dex', ['items' => [
            ['key' => 'first_snow', 'date' => '2026-11-02', 'city' => '哈尔滨'],
            ['key' => 'heat', 'date' => '2026-08-01', 'city' => '武汉'],
        ]])->assertOk();
        $rows = collect($this->actingAs($me)->getJson('/api/v1/me/dex')->json('data'))->keyBy('key');
        $this->assertSame(['2026-11-02', '哈尔滨'], [$rows['first_snow']['date'], $rows['first_snow']['city']]);
        $this->assertSame(['2026-07-01', '广州'], [$rows['heat']['date'], $rows['heat']['city']]);

        $this->actingAs($other)->getJson('/api/v1/me/dex')->assertOk()->assertJsonCount(0, 'data');
        $this->actingAs($me)->putJson('/api/v1/me/dex', ['items' => [['key' => 'rainbow', 'date' => '2026-11-02']]])->assertStatus(422);
        $this->actingAs($me)->putJson('/api/v1/me/dex', ['items' => [['key' => 'heat', 'date' => now()->addDays(3)->toDateString()]]])->assertStatus(422);

        // 注销时一起删
        $me->delete();
        $this->assertDatabaseCount('dex_unlocks', 0);
    }
}
