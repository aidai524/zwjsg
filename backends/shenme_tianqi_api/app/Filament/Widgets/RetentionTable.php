<?php

namespace App\Filament\Widgets;

use App\Services\AnalyticsReport;
use Carbon\CarbonImmutable;
use Filament\Widgets\Widget;

/** 最近 14 天每天新装的手机，第 2 天、第 8 天还有多少在用 */
class RetentionTable extends Widget
{
    protected static ?int $sort = 5;

    protected int|string|array $columnSpan = 'full';

    protected string $view = 'filament.widgets.retention-table';

    protected function getViewData(): array
    {
        $report = app(AnalyticsReport::class);
        $today = CarbonImmutable::today();
        $rows = [];
        for ($i = 1; $i <= 14; $i++) {
            $cohort = $today->subDays($i)->toDateString();
            $rows[] = [
                'date' => $cohort,
                'new' => $report->newInstalls($cohort),
                'd1' => StatsOverview::percent($report->retention($cohort, 1)),
                'd7' => StatsOverview::percent($report->retention($cohort, 7)),
            ];
        }

        return ['rows' => $rows];
    }
}
