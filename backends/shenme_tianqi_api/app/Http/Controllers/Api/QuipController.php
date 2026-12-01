<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Quip;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

/**
 * 用户投稿吐槽（2026-12-01，需求文档第二版的“用户投稿文案，审核后入库”）。
 * 登录后投，一天最多 10 条；进待审核，管理后台通过了才进文案库（照样是人写的，不用 AI 生成）
 */
class QuipController extends Controller
{
    /** 投稿页要的：能投哪些天气、三档的名字、字数上限、规矩。不用登录 */
    public function meta(): JsonResponse
    {
        return response()->json(['data' => [
            'triggers' => collect(config('weather.quip_triggers'))->map(fn (string $name, string $key) => ['key' => $key, 'name' => $name])->values(),
            'levels' => ['正经', '损友', '毒舌'],
            'max_length' => config('weather.quip_submit.max_length'),
            'daily_cap' => config('weather.quip_submit.daily_cap'),
        ]]);
    }

    /** 我投过的（最近 50 条）和审核结果 */
    public function index(Request $request): JsonResponse
    {
        $rows = Quip::where('user_id', $request->user()->id)->where('source', 'user')->latest('id')->limit(50)->get();

        return response()->json(['data' => $rows->map(self::row(...))->all()]);
    }

    public function store(Request $request): JsonResponse
    {
        $cfg = config('weather.quip_submit');
        $data = $request->validate([
            'trigger' => ['required', Rule::in(array_keys(config('weather.quip_triggers')))],
            'level' => ['required', 'integer', 'in:0,1,2'],
            'text' => ['required', 'string', 'max:'.$cfg['max_length']],
        ]);
        $text = trim((string) preg_replace('/\s+/u', ' ', $data['text']));
        if ($text === '') {
            throw ValidationException::withMessages(['text' => '写点什么再投']);
        }

        $user = $request->user();
        $today = Quip::where('user_id', $user->id)->where('created_at', '>=', now()->subDay())->count();
        abort_if($today >= $cfg['daily_cap'], 429, "一天最多投 {$cfg['daily_cap']} 条，明天再来");
        if (Quip::where('trigger', $data['trigger'])->where('text', $text)->exists()) {
            throw ValidationException::withMessages(['text' => '这句已经有人写过了']);
        }

        $quip = Quip::create([
            'trigger' => $data['trigger'],
            'level' => (int) $data['level'],
            'text' => $text,
            'source' => 'user',
            'user_id' => $user->id,
            'status' => Quip::PENDING,
        ]);

        return response()->json(['data' => self::row($quip)], 201);
    }

    private static function row(Quip $q): array
    {
        return [
            'id' => $q->id,
            'trigger' => $q->trigger,
            'trigger_name' => config("weather.quip_triggers.{$q->trigger}") ?? $q->trigger,
            'level' => $q->level,
            'text' => $q->text,
            'status' => $q->status,
            'created_at' => $q->created_at?->toIso8601String(),
        ];
    }
}
