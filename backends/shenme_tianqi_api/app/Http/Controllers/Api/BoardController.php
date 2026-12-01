<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\BoardDay;
use Illuminate\Http\JsonResponse;

/**
 * 全国鬼天气榜（2026-12-01）：每天早上 weather:board 算好，这里只读。不用登录。
 * 今天的还没算出来时给昨天的（stale = true）
 */
class BoardController extends Controller
{
    public function show(): JsonResponse
    {
        $today = now('Asia/Shanghai')->toDateString();
        $date = BoardDay::whereNotNull('rank')->where('date', '<=', $today)->max('date');
        if ($date === null) {
            return response()->json(['data' => ['date' => null, 'stale' => false, 'items' => [], 'attributions' => [], 'credit' => WeatherController::CREDIT]]);
        }

        $rows = BoardDay::where('date', $date)->whereNotNull('rank')->orderBy('rank')->get();

        return response()->json(['data' => [
            'date' => $date,
            'stale' => $date !== $today,
            'items' => $rows->map(fn (BoardDay $b) => [
                'rank' => $b->rank,
                'location_id' => $b->location_id,
                'name' => $b->name,
                'adm' => $b->adm,
                'score' => $b->score,
                'reasons' => $b->reasons,
                'temp_max' => $b->temp_max,
                'temp_min' => $b->temp_min,
                'text' => $b->text,
                'cond' => $b->cond,
                'outfit' => $b->outfit,
            ])->all(),
            // 榜上用了预警，和风要求原样显示来源
            'attributions' => $rows->pluck('attributions')->flatten()->unique()->values()->all(),
            'credit' => WeatherController::CREDIT,
        ]]);
    }
}
