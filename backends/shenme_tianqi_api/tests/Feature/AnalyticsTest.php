<?php

namespace Tests\Feature;

use App\Http\Controllers\Api\AnalyticsController;
use App\Models\AnalyticsEvent;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class AnalyticsTest extends TestCase
{
    use RefreshDatabase;

    private function day(int $ago): string
    {
        return now()->subDays($ago)->toDateString();
    }

    private function send(string $install, array $days, string $platform = 'ios')
    {
        return $this->postJson('/api/v1/analytics/events', ['install_id' => $install, 'platform' => $platform, 'days' => $days]);
    }

    public function test_store_keeps_known_events_takes_the_bigger_count_and_never_stores_the_raw_id(): void
    {
        $install = (string) Str::uuid();
        $this->send($install, [
            ['date' => $this->day(0), 'events' => ['open' => 1, 'card_opened' => 2, 'city' => 1, 'beijing' => 5]],
            ['date' => $this->day(1), 'events' => ['open' => 1, 'board_opened' => 1]],
            ['date' => $this->day(40), 'events' => ['open' => 1]],
        ])->assertOk();
        $this->assertSame(4, AnalyticsEvent::count());
        $this->assertSame(0, AnalyticsEvent::where('install', $install)->count());
        $this->assertSame(1, AnalyticsEvent::where('install', AnalyticsController::hash($install))->where('event', 'board_opened')->count());

        $this->send($install, [['date' => $this->day(0), 'events' => ['card_opened' => 1, 'open' => 3]]])->assertOk();
        $this->assertSame(2, AnalyticsEvent::where('event', 'card_opened')->value('count'));
        $this->assertSame(3, AnalyticsEvent::where('event', 'open')->where('date', $this->day(0))->value('count'));
        $this->send('not-a-uuid', [['date' => $this->day(0), 'events' => ['open' => 1]]])->assertStatus(422);
    }

    public function test_turning_stats_off_deletes_everything_from_that_phone(): void
    {
        $mine = (string) Str::uuid();
        $other = (string) Str::uuid();
        $this->send($mine, [['date' => $this->day(0), 'events' => ['open' => 1, 'onboarded' => 1]]]);
        $this->send($other, [['date' => $this->day(0), 'events' => ['open' => 1]]]);

        $this->deleteJson('/api/v1/analytics/install', ['install_id' => $mine])->assertOk()->assertJson(['deleted' => 2]);
        $this->assertSame(1, AnalyticsEvent::count());
    }
}
