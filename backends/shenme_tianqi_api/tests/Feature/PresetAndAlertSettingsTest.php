<?php

namespace Tests\Feature;

use App\Models\CareGroup;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

class PresetAndAlertSettingsTest extends TestCase
{
    use RefreshDatabase, WeatherFixtures;

    public function test_preset_and_rain_alert_are_settings(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user)->getJson('/api/v1/me')->assertOk()
            ->assertJsonPath('data.avatar_preset', null)
            ->assertJsonPath('data.rain_alert_on', true);

        $this->actingAs($user)->patchJson('/api/v1/me/settings', ['avatar_preset' => 'bun', 'rain_alert_on' => false])->assertOk()
            ->assertJsonPath('data.avatar_preset', 'bun')
            ->assertJsonPath('data.rain_alert_on', false);
        $this->actingAs($user)->patchJson('/api/v1/me/settings', ['avatar_preset' => 'unicorn'])->assertStatus(422);
        $this->actingAs($user)->patchJson('/api/v1/me/settings', ['avatar_preset' => null])->assertOk()->assertJsonPath('data.avatar_preset', null);
    }

    public function test_group_members_carry_the_preset_name_only(): void
    {
        $this->fakeQWeather();
        $me = User::factory()->create(['avatar_preset' => 'curly']);
        $mom = User::factory()->create(['avatar_preset' => 'long']);
        $group = CareGroup::create(['name' => '家', 'invite_code' => 'ABCD1234', 'owner_id' => $me->id]);
        $group->members()->attach([$me->id, $mom->id]);

        $members = collect($this->actingAs($me)->getJson("/api/v1/care-groups/{$group->id}")->assertOk()->json('data.members'))->keyBy('id');
        $this->assertSame('long', $members[$mom->id]['avatar_preset']);
        $this->assertNull($members[$mom->id]['avatar_url']);
    }
}
