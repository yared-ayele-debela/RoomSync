<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class HouseholdTest extends TestCase
{
    use RefreshDatabase;

    public function test_authenticated_user_can_create_and_list_households(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $createResponse = $this->postJson('/api/v1/households', [
            'name' => 'Maple Street Apt 4B',
            'currency_code' => 'eur',
        ]);

        $createResponse->assertCreated()
            ->assertJsonPath('data.name', 'Maple Street Apt 4B')
            ->assertJsonPath('data.currency_code', 'EUR')
            ->assertJsonPath('data.my_role', 'owner');

        $householdId = (string) $createResponse->json('data.id');

        $listResponse = $this->getJson('/api/v1/households');
        $listResponse->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $householdId)
            ->assertJsonPath('data.0.my_role', 'owner')
            ->assertJsonPath('data.0.members_count', 1);

        $showResponse = $this->getJson("/api/v1/households/{$householdId}");
        $showResponse->assertOk()
            ->assertJsonPath('data.id', $householdId)
            ->assertJsonCount(1, 'data.members');
    }

    public function test_non_member_cannot_view_or_update_household(): void
    {
        $owner = User::factory()->create();
        $outsider = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Private Home');

        Sanctum::actingAs($outsider);

        $this->getJson("/api/v1/households/{$household->uuid}")
            ->assertForbidden()
            ->assertJsonPath('code', 'FORBIDDEN');

        $this->patchJson("/api/v1/households/{$household->uuid}", ['name' => 'Hacked'])
            ->assertForbidden()
            ->assertJsonPath('code', 'FORBIDDEN');
    }

    public function test_member_can_view_but_only_owner_can_update_household(): void
    {
        $owner = User::factory()->create();
        $memberUser = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Oak House');
        HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $memberUser->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        Sanctum::actingAs($memberUser);

        $this->getJson("/api/v1/households/{$household->uuid}")
            ->assertOk()
            ->assertJsonPath('data.my_role', 'member');

        $this->patchJson("/api/v1/households/{$household->uuid}", ['name' => 'Renamed'])
            ->assertForbidden();

        Sanctum::actingAs($owner);

        $this->patchJson("/api/v1/households/{$household->uuid}", [
            'name' => 'Oak House Updated',
            'currency_code' => 'GBP',
        ])
            ->assertOk()
            ->assertJsonPath('data.name', 'Oak House Updated')
            ->assertJsonPath('data.currency_code', 'GBP');
    }
}
