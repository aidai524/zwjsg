<?php

namespace App\Http\Middleware;

use App\Models\User;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Symfony\Component\HttpFoundation\Response;

/**
 * 登录了的人用 App 时（打开 App 会查天气、登记推送），记下今天打开过（只记用户本地日期）。
 * 早安播报看它：连续 7 天没打开的改成每周一次。桌面小组件不带登录，不算打开。
 * 挂在要登录的接口和查天气的接口上；查天气不登录也能用，所以按 sanctum 看有没有带登录。
 */
class RecordAppOpen
{
    public function handle(Request $request, Closure $next): Response
    {
        $response = $next($request);

        $user = Auth::guard('sanctum')->user();
        if ($user instanceof User) {
            $user->recordOpen();
        }

        return $response;
    }
}
