<?php

namespace Tests\Feature;

use App\Filament\Resources\DogGroups\Pages\ListDogGroups;
use App\Filament\Resources\Users\Pages\ListUsers;
use App\Filament\Resources\Users\Pages\ViewUser;
use App\Filament\Widgets\RetentionTable;
use App\Filament\Widgets\StatsOverview;
use App\Models\Admin;
use App\Models\DogGroup;
use App\Models\User;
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
        $this->get('/admin/login')->assertOk()->assertSee('再玩我是狗');

        $this->actingAs(User::factory()->create(), 'web')->get('/admin')->assertRedirect('/admin/login');

        // 首页的数字是延迟加载的组件，单独在下面测
        $this->actingAs(Admin::factory()->create(), 'admin')->get('/admin')->assertOk()->assertSee('再玩我是狗 · 管理后台');
    }

    public function test_users_list_masks_phone_numbers_and_can_clear_a_bad_nickname(): void
    {
        $this->actingAs(Admin::factory()->create(), 'admin');
        $user = User::factory()->create(['phone' => '13812345678', 'nickname' => '违规昵称']);

        Livewire::test(ListUsers::class)
            ->assertCanSeeTableRecords([$user])
            ->assertSee('138****5678')
            ->assertDontSee('13812345678')
            ->callTableAction('clearNickname', $user);
        $this->assertNull($user->fresh()->nickname);

        Livewire::test(ViewUser::class, ['record' => $user->id])->assertOk()->assertSee('138****5678');
        $this->get("/admin/users/{$user->id}/edit")->assertNotFound();
    }

    public function test_groups_can_be_renamed_to_default_or_disbanded(): void
    {
        $this->actingAs(Admin::factory()->create(), 'admin');
        $owner = User::factory()->create();
        $group = DogGroup::create(['name' => '违规群名', 'invite_code' => DogGroup::newInviteCode(), 'owner_id' => $owner->id]);
        $group->members()->attach($owner->id);

        Livewire::test(ListDogGroups::class)
            ->assertCanSeeTableRecords([$group])
            ->callTableAction('resetName', $group);
        $this->assertSame("狗窝 #{$group->id}", $group->fresh()->name);

        Livewire::test(ListDogGroups::class)->callTableAction('delete', $group);
        $this->assertNull(DogGroup::find($group->id));
        $this->assertNotNull($owner->fresh());
    }

    public function test_dashboard_widgets_render_without_data(): void
    {
        $this->actingAs(Admin::factory()->create(), 'admin');
        Livewire::test(StatsOverview::class)->assertOk()->assertSee('次日留存');
        Livewire::test(RetentionTable::class)->assertOk()->assertSee('新装那天');
    }

    public function test_admin_create_command(): void
    {
        $this->artisan('admin:create', ['email' => 'boss@example.com'])
            ->expectsQuestion('密码（至少 10 位，不显示）', 'correct-horse-battery')
            ->expectsQuestion('再输一遍', 'correct-horse-battery')
            ->assertExitCode(0);
        $this->assertTrue(Hash::check('correct-horse-battery', Admin::where('email', 'boss@example.com')->value('password')));

        $this->artisan('admin:create', ['email' => 'x@example.com'])
            ->expectsQuestion('密码（至少 10 位，不显示）', 'short')
            ->assertExitCode(1);
    }
}
