<?php

namespace Tests\Feature;

use App\Filament\Resources\CareGroups\Pages\ListCareGroups;
use App\Filament\Resources\Quips\Pages\CreateQuip;
use App\Filament\Resources\Quips\Pages\ListQuips;
use App\Filament\Resources\Users\Pages\ListUsers;
use App\Filament\Resources\Users\Pages\ViewUser;
use App\Filament\Widgets\CareStats;
use App\Filament\Widgets\RetentionTable;
use App\Filament\Widgets\StatsOverview;
use App\Models\Admin;
use App\Models\AnalyticsEvent;
use App\Models\CareGroup;
use App\Models\Quip;
use App\Models\User;
use App\Services\AnalyticsReport;
use App\Services\QuipPicker;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Livewire\Livewire;
use Tests\TestCase;

class AdminTest extends TestCase
{
    use RefreshDatabase;

    public function test_only_admins_get_in_and_app_users_cannot(): void
    {
        $this->get('/admin')->assertRedirect('/admin/login');
        $this->get('/admin/login')->assertOk()->assertSee('什么鬼天气');
        $this->actingAs(User::factory()->create(), 'web')->get('/admin')->assertRedirect('/admin/login');
        $this->actingAs(Admin::factory()->create(), 'admin')->get('/admin')->assertOk()->assertSee('什么鬼天气 · 管理后台');
    }

    public function test_users_list_masks_phone_numbers_and_can_clear_a_bad_nickname(): void
    {
        $this->actingAs(Admin::factory()->create(), 'admin');
        $user = User::factory()->create(['phone' => '13812345678', 'nickname' => '违规昵称', 'avatar_preset' => 'bun']);

        Livewire::test(ListUsers::class)
            ->assertCanSeeTableRecords([$user])
            ->assertSee('138****5678')
            ->assertDontSee('13812345678')
            ->assertSee('预设：丸子头')
            ->callTableAction('clearNickname', $user);
        $this->assertNull($user->fresh()->nickname);

        Livewire::test(ViewUser::class, ['record' => $user->id])->assertOk()->assertSee('138****5678');
        $this->get("/admin/users/{$user->id}/edit")->assertNotFound();
    }

    public function test_care_groups_can_be_renamed_to_default_or_disbanded(): void
    {
        $this->actingAs(Admin::factory()->create(), 'admin');
        $owner = User::factory()->create();
        $group = CareGroup::create(['name' => '违规群名', 'invite_code' => CareGroup::newInviteCode(), 'owner_id' => $owner->id]);
        $group->members()->attach($owner->id);

        Livewire::test(ListCareGroups::class)->assertCanSeeTableRecords([$group])->callTableAction('resetName', $group);
        $this->assertSame("关心群 #{$group->id}", $group->fresh()->name);

        Livewire::test(ListCareGroups::class)->callTableAction('delete', $group);
        $this->assertNull(CareGroup::find($group->id));
        $this->assertNotNull($owner->fresh());
    }

    public function test_quips_can_be_written_and_submissions_reviewed(): void
    {
        $this->actingAs(Admin::factory()->create(), 'admin');
        $pending = Quip::create(['trigger' => 'snow', 'level' => 1, 'text' => '投稿的雪', 'source' => 'user', 'status' => Quip::PENDING]);
        $this->assertNotSame('投稿的雪', app(QuipPicker::class)->pick('snow', 1, 'x'));

        Livewire::test(ListQuips::class)->assertCanSeeTableRecords([$pending])->callTableAction('approve', $pending);
        $this->assertSame(Quip::APPROVED, $pending->fresh()->status);
        $this->assertNotNull($pending->fresh()->reviewed_at);

        Livewire::test(CreateQuip::class)
            ->fillForm(['trigger' => 'humid', 'level' => 2, 'text' => '后台写的回南天', 'adm' => '广东省', 'status' => 'approved'])
            ->call('create')
            ->assertHasNoFormErrors();
        $this->assertSame('staff', Quip::where('text', '后台写的回南天')->value('source'));

        Livewire::test(CreateQuip::class)
            ->fillForm(['trigger' => 'hot', 'level' => 1, 'text' => str_repeat('热', 31), 'status' => 'approved'])
            ->call('create')
            ->assertHasFormErrors(['text']);
    }

    public function test_dashboard_widgets_render_and_report_counts_care_numbers(): void
    {
        $this->actingAs(Admin::factory()->create(), 'admin');
        Livewire::test(StatsOverview::class)->assertOk()->assertSee('早安推送打开率');
        Livewire::test(CareStats::class)->assertOk()->assertSee('提醒回执率');
        Livewire::test(RetentionTable::class)->assertOk()->assertSee('新装那天');

        $day = now()->toDateString();
        foreach (['a' => ['open', 'card_opened'], 'b' => ['open']] as $install => $events) {
            foreach ($events as $event) {
                AnalyticsEvent::create(['date' => $day, 'install' => $install, 'platform' => 'ios', 'event' => $event, 'count' => 1]);
            }
        }
        User::factory()->create(['snark_level' => 2, 'morning_push_on' => false]);
        User::factory()->create(['snark_level' => 1]);
        $report = app(AnalyticsReport::class);
        $this->assertSame(0.5, $report->rate('card_opened', $day));
        $this->assertSame(0.5, $report->pushOffRate());
        $this->assertSame([0.0, 0.5, 0.5], $report->snarkShares());
        $this->assertNull($report->ackRate());
    }

    public function test_admin_create_command(): void
    {
        $this->artisan('admin:create', ['email' => 'boss@example.com'])
            ->expectsQuestion('密码（至少 10 位，不显示）', 'correct-horse-battery')
            ->expectsQuestion('再输一遍', 'correct-horse-battery')
            ->assertExitCode(0);
        $this->assertTrue(Hash::check('correct-horse-battery', Admin::where('email', 'boss@example.com')->value('password')));
    }
}
