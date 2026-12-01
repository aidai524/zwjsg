<?php

namespace Tests\Feature;

use App\Http\Controllers\Api\AnalyticsController;
use App\Models\AnalyticsEvent;
use App\Models\DailyRecord;
use App\Models\User;
use App\Services\AnalyticsReport;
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

    private function send(string $install, array $days, string $platform = 'android')
    {
        return $this->postJson('/api/v1/analytics/events', ['install_id' => $install, 'platform' => $platform, 'days' => $days]);
    }

    public function test_store_keeps_known_events_takes_the_bigger_count_and_never_stores_the_raw_id(): void
    {
        $install = (string) Str::uuid();
        $this->send($install, [
            ['date' => $this->day(0), 'events' => ['open' => 1, 'card_shared' => 2, 'app_minutes' => 300, 'douyin' => 5]],
            ['date' => $this->day(1), 'events' => ['open' => 1]],
            ['date' => $this->day(40), 'events' => ['open' => 1]],
        ])->assertOk();
        $this->assertSame(3, AnalyticsEvent::count());
        $this->assertSame(0, AnalyticsEvent::where('install', $install)->count());
        $this->assertSame(1, AnalyticsEvent::where('install', AnalyticsController::hash($install))->where('event', 'open')->where('date', $this->day(1))->count());

        // 同一天再交一次：只留大的
        $this->send($install, [['date' => $this->day(0), 'events' => ['card_shared' => 1, 'open' => 3]]])->assertOk();
        $this->assertSame(2, AnalyticsEvent::where('event', 'card_shared')->value('count'));
        $this->assertSame(3, AnalyticsEvent::where('event', 'open')->where('date', $this->day(0))->value('count'));

        $this->send('not-a-uuid', [['date' => $this->day(0), 'events' => ['open' => 1]]])->assertStatus(422);
        $this->postJson('/api/v1/analytics/events', ['install_id' => $install, 'platform' => 'ios', 'days' => array_fill(0, 15, ['date' => $this->day(0), 'events' => ['open' => 1]])])->assertStatus(422);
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

    public function test_report_counts_active_new_retention_share_rate_and_human_days(): void
    {
        $a = (string) Str::uuid();
        $b = (string) Str::uuid();
        $c = (string) Str::uuid();
        // a、b 8 天前新装；a 第 2 天、第 8 天都回来了；c 昨天新装、晒了结算卡
        $this->send($a, [['date' => $this->day(8), 'events' => ['open' => 1]], ['date' => $this->day(7), 'events' => ['open' => 1]], ['date' => $this->day(1), 'events' => ['open' => 1]]]);
        $this->send($b, [['date' => $this->day(8), 'events' => ['open' => 1]]]);
        $this->send($c, [['date' => $this->day(1), 'events' => ['open' => 2, 'card_shared' => 1]]]);
        $user = User::factory()->create();
        DailyRecord::create(['user_id' => $user->id, 'date' => $this->day(1), 'dog_percent' => 20, 'stage' => 0, 'minutes_used' => 36]);
        DailyRecord::create(['user_id' => User::factory()->create()->id, 'date' => $this->day(1), 'dog_percent' => 90, 'stage' => 3, 'minutes_used' => 162]);

        $report = app(AnalyticsReport::class);
        $this->assertSame(2, $report->dau($this->day(1)));
        $this->assertSame(2, $report->newInstalls($this->day(8)));
        $this->assertSame(1, $report->newInstalls($this->day(1)));
        $this->assertSame(0.5, $report->retention($this->day(8), 1));
        $this->assertSame(0.5, $report->retention($this->day(8), 7));
        $this->assertNull($report->retention($this->day(1), 7));
        $this->assertSame(0.5, $report->shareRate($this->day(1)));
        $this->assertNull($report->shareRate($this->day(3)));
        $this->assertSame(0.5, $report->humanRatio($this->day(1)));
        $this->assertCount(30, $report->series(30));
    }
}
