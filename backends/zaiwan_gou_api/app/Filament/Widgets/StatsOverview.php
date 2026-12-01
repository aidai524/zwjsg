<?php

namespace App\Filament\Widgets;

use App\Services\AnalyticsReport;
use Carbon\CarbonImmutable;
use Filament\Widgets\StatsOverviewWidget;
use Filament\Widgets\StatsOverviewWidget\Stat;

/** 首页最上面一排：今天的活跃和新装，昨天的留存、分享率、做人占比（昨天过完了，数字才准） */
class StatsOverview extends StatsOverviewWidget
{
    protected static ?int $sort = 1;

    protected ?string $heading = '内测要看的数';

    protected function getStats(): array
    {
        $report = app(AnalyticsReport::class);
        $today = CarbonImmutable::today();
        $yesterday = $today->subDay()->toDateString();
        $d1 = $report->retention($today->subDays(2)->toDateString(), 1, $yesterday);
        $d7 = $report->retention($today->subDays(8)->toDateString(), 7, $yesterday);

        return [
            Stat::make('今天活跃', $report->dau($today->toDateString()))->description('今天打开过 App 的手机'),
            Stat::make('今天新装', $report->newInstalls($today->toDateString()))->description('今天第一次打开'),
            Stat::make('次日留存', self::percent($d1))->description('前天新装的，昨天又打开'),
            Stat::make('七日留存', self::percent($d7))->description('8 天前新装的，昨天又打开'),
            Stat::make('结算卡分享率', self::percent($report->shareRate($yesterday)))->description('昨天晒过结算卡的 ÷ 昨天活跃的'),
            Stat::make('做人天数占比', self::percent($report->humanRatio($yesterday)))->description('昨天上报的人里狗度低于 30% 的（只有安卓）'),
            Stat::make('注册用户', $report->registeredUsers())->description('登录过的账号'),
        ];
    }

    public static function percent(?float $value): string
    {
        return $value === null ? '—' : round($value * 100, 1).'%';
    }
}
