<?php

namespace App\Filament\Widgets;

use App\Services\AnalyticsReport;
use Filament\Widgets\StatsOverviewWidget;
use Filament\Widgets\StatsOverviewWidget\Stat;

/** 第二排：服务端自己知道的数（只有登录的人）：关心群和推送 */
class CareStats extends StatsOverviewWidget
{
    protected static ?int $sort = 2;

    protected ?string $heading = '关心群和推送（登录的人）';

    protected function getStats(): array
    {
        $report = app(AnalyticsReport::class);
        $snark = $report->snarkShares();

        return [
            Stat::make('注册用户', $report->registeredUsers())->description('登录过的账号'),
            Stat::make('关心群', $report->groups())->description('现在有几个群'),
            Stat::make('关心群拉新（估）', $report->careInvites())->description('最近 30 天被拉进群、进群前一天内才注册的人'),
            Stat::make('提醒回执率', StatsOverview::percent($report->ackRate()))->description('最近 7 天送到的提醒里点了“收到 ♥”的'),
            Stat::make('群静音率', StatsOverview::percent($report->muteRate()))->description('群里的人静音过别人或整个群的比例'),
            Stat::make('关掉早安播报', StatsOverview::percent($report->pushOffRate()))->description('账号里关掉早安播报的比例'),
            Stat::make('毒舌档位', $snark === null ? '—' : implode(' / ', array_map(fn ($v) => StatsOverview::percent($v), $snark)))
                ->description('正经 / 损友 / 毒舌'),
        ];
    }
}
