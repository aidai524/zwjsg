<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\DexUnlock;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * 天气图鉴（2026-12-01）：解锁是 App 按服务端给的 view.dex 在手机上记的，登录后传上来备份，换手机能找回。
 * 图鉴只给自己看，不比较、不排名，所以不再按天气核对一遍
 */
class DexController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        return response()->json(['data' => $this->rows($request)]);
    }

    /** 手机上的记录传上来：没有的加上，已有的留更早的那天 */
    public function sync(Request $request): JsonResponse
    {
        $data = $request->validate([
            'items' => ['present', 'array', 'max:50'],
            'items.*.key' => ['required', Rule::in(array_keys(config('weather.dex')))],
            'items.*.date' => ['required', 'date_format:Y-m-d', 'before_or_equal:'.now()->addDay()->toDateString()],
            'items.*.city' => ['nullable', 'string', 'max:64'],
        ]);
        $user = $request->user();

        foreach ($data['items'] as $item) {
            $row = DexUnlock::firstOrNew(['user_id' => $user->id, 'key' => $item['key']]);
            if (! $row->exists || $item['date'] < $row->date) {
                $row->fill(['date' => $item['date'], 'city' => $item['city'] ?? null])->save();
            }
        }

        return response()->json(['data' => $this->rows($request)]);
    }

    private function rows(Request $request): array
    {
        return $request->user()->dexUnlocks()->orderBy('date')->get()
            ->map(fn (DexUnlock $d) => ['key' => $d->key, 'date' => $d->date, 'city' => $d->city])
            ->all();
    }
}
