<?php

namespace Tests\Feature;

use App\Services\WeatherInterpreter;
use Carbon\CarbonImmutable;
use Illuminate\Support\Carbon;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

/** 2026-12-01 加的规则：三种新天气、通勤和跑步两张卡、节气、图鉴 */
class WeatherExtrasTest extends TestCase
{
    use WeatherFixtures;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function interpret(array $snap, ?string $adm = null): array
    {
        return app(WeatherInterpreter::class)->interpret($snap, $adm);
    }

    public function test_hail_sleet_and_fog_are_their_own_conditions(): void
    {
        $i = app(WeatherInterpreter::class);
        $this->assertSame('hail', $i->iconCond(304));
        $this->assertSame('thunder', $i->iconCond(302));
        $this->assertSame('sleet', $i->iconCond(404));
        $this->assertSame('sleet', $i->iconCond(313));
        $this->assertSame('snow', $i->iconCond(400));
        $this->assertSame('fog', $i->iconCond(501));
        $this->assertSame('smog', $i->iconCond(502));
        $this->assertSame('smog', $i->iconCond(512));
        $this->assertSame('dust', $i->iconCond(507));
    }

    public function test_new_conditions_borrow_quips_and_have_their_own_care_phrases(): void
    {
        $hail = $this->interpret($this->snap(['icon' => 304, 'text' => '雷阵雨伴有冰雹']));
        $this->assertSame('hail', $hail['cond']);
        $this->assertSame('thunder', $hail['quip_trigger']);
        $this->assertSame('hail', $hail['care_topic']);

        // 雾、雨夹雪没有专门的吐槽：按冷热挑，不拿“空气差”“下雪”的话硬套
        $fog = $this->interpret($this->snap(['icon' => 501, 'text' => '雾', 'feels_like' => 8]));
        $this->assertSame('fog', $fog['cond']);
        $this->assertSame('cold', $fog['quip_trigger']);
        $this->assertSame('fog', $fog['care_topic']);

        foreach (['hail', 'sleet', 'fog'] as $topic) {
            $this->assertNotEmpty(config("weather.care.phrases.$topic"), $topic);
        }
    }

    public function test_commute_looks_at_the_next_rush_hour(): void
    {
        Carbon::setTestNow('2026-11-05 23:00:00'); // 北京时间 11-06 07:00

        $rain = $this->interpret($this->snap(hourly: $this->hours('2026-11-06', [8 => ['pop' => 60]])))['decisions']['commute'];
        $this->assertSame(['early', '早点走', '今早8点降水概率 60%'], [$rain['verdict'], $rain['label'], $rain['reason']]);

        // 早高峰过了，看晚高峰
        $evening = array_slice($this->hours('2026-11-06', [18 => ['icon' => 501, 'text' => '雾']]), 10);
        $this->assertSame('今晚18点有雾', $this->interpret($this->snap(hourly: $evening))['decisions']['commute']['reason']);

        $wind = $this->interpret($this->snap(hourly: $this->hours('2026-11-06', [9 => ['wind_scale' => 7]])))['decisions']['commute'];
        $this->assertSame('今早9点风力 7 级', $wind['reason']);

        $ok = $this->interpret($this->snap())['decisions']['commute'];
        $this->assertSame(['ok', '照常', '今早高峰天气正常'], [$ok['verdict'], $ok['label'], $ok['reason']]);
    }

    public function test_running_checks_rain_air_temperature_and_wind(): void
    {
        $snap = $this->snap(['feels_like' => 20]);
        $snap['air'] = ['aqi' => 40, 'category' => '优', 'primary' => ''];
        $this->assertSame(['yes', '跑', '体感 20°，空气优'], array_values(array_intersect_key(
            $this->interpret($snap)['decisions']['running'], array_flip(['verdict', 'label', 'reason']),
        )));

        $snap['air']['aqi'] = 180;
        $this->assertSame('空气质量指数 180，换室内吧', $this->interpret($snap)['decisions']['running']['reason']);

        $snap['air']['aqi'] = 40;
        $snap['now']['feels_like'] = 33;
        $this->assertSame('体感 33°，太热了', $this->interpret($snap)['decisions']['running']['reason']);

        $wet = $this->snap(hourly: $this->hours('2026-11-06', [7 => ['pop' => 50]]));
        $this->assertSame('7点前后可能下雨', $this->interpret($wet)['decisions']['running']['reason']);

        $raining = $this->snap(['icon' => 305, 'text' => '小雨']);
        $this->assertSame('外面正在下小雨', $this->interpret($raining)['decisions']['running']['reason']);
    }

    public function test_solar_terms_follow_beijing_dates_and_skip_serious_mode(): void
    {
        $i = app(WeatherInterpreter::class);
        $this->assertSame('daxue', $i->solarTerm(CarbonImmutable::parse('2026-12-07', 'Asia/Shanghai')));
        $this->assertSame('dongzhi', $i->solarTerm(CarbonImmutable::parse('2026-12-22', 'Asia/Shanghai')));
        $this->assertNull($i->solarTerm(CarbonImmutable::parse('2026-12-08', 'Asia/Shanghai')));
        $this->assertSame('lichun', $i->solarTerm(CarbonImmutable::parse('2029-02-03', 'Asia/Shanghai')));
        // 香港天文台：2026 年雨水 2 月 18 日 23:52、芒种 6 月 5 日 23:48，2027 年立冬 11 月 7 日 23:39
        $this->assertSame('yushui', $i->solarTerm(CarbonImmutable::parse('2026-02-18', 'Asia/Shanghai')));
        $this->assertSame('mangzhong', $i->solarTerm(CarbonImmutable::parse('2026-06-05', 'Asia/Shanghai')));
        $this->assertSame('lidong', $i->solarTerm(CarbonImmutable::parse('2027-11-07', 'Asia/Shanghai')));

        $names = array_values(config('weather.solar_terms.2026'));
        sort($names);
        foreach (config('weather.solar_terms') as $year => $terms) {
            $this->assertCount(24, $terms, (string) $year);
            $these = array_values($terms);
            sort($these);
            $this->assertSame($names, $these, (string) $year);
        }

        Carbon::setTestNow('2026-12-06 16:30:00'); // UTC，北京时间 12-07 00:30
        $this->assertSame('daxue', $this->interpret($this->snap())['solar_term']);
        $serious = $this->snap(warnings: [['id' => '1', 'sender' => '', 'pub_time' => null, 'title' => 't', 'text' => '', 'type_name' => '大风', 'color' => 'Yellow']]);
        $this->assertNull($this->interpret($serious)['solar_term']);
    }

    public function test_dex_keys_come_from_what_is_happening(): void
    {
        $i = app(WeatherInterpreter::class);
        $this->assertSame([], $i->dex($this->snap()));
        $this->assertContains('first_snow', $i->dex($this->snap(['icon' => 400, 'text' => '小雪'])));
        $this->assertContains('heat', $i->dex($this->snap(daily: [$this->day('2026-11-06', ['temp_max' => 36, 'temp_min' => 27])])));
        $this->assertContains('four_seasons', $i->dex($this->snap(daily: [$this->day('2026-11-06', ['temp_max' => 26, 'temp_min' => 10])])));
        $typhoon = $this->snap(warnings: [['id' => '1', 'sender' => '', 'pub_time' => null, 'title' => '', 'text' => '', 'type_name' => '台风', 'color' => 'Blue']]);
        $this->assertContains('typhoon', $i->dex($typhoon));

        $nice = $this->snap(['feels_like' => 22, 'icon' => 100, 'text' => '晴']);
        $nice['air'] = ['aqi' => 40, 'category' => '优', 'primary' => ''];
        $this->assertEqualsCanonicalizing(['blue_sky', 'perfect'], $i->dex($nice));

        $wet = $nice;
        $wet['hourly'] = $this->hours('2026-11-06', [15 => ['pop' => 40]]);
        $this->assertSame(['blue_sky'], $i->dex($wet));

        // 只出现 config/weather.php 里有的
        $all = $i->dex($this->snap(['icon' => 304, 'wind_scale' => 8, 'temp' => 33, 'humidity' => 80]));
        $this->assertSame([], array_diff($all, array_keys(config('weather.dex'))));
        $this->assertContains('hail', $all);
        $this->assertContains('gale', $all);
        $this->assertContains('sauna', $all);
    }
}
