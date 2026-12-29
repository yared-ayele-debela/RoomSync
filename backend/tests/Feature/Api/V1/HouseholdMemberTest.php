<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class HouseholdMemberTest extends TestCase
{
    use RefreshDatabase;

    public function test_owner_can_manage_roles_and_last_owner_is_protected(): void
    {
        $owner = User::factory()->create();
        $memberUser = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Cedar Loft');
        $ownerMembership = $household->members()->where('user_id', $owner->id)->firstOrFail();

        $memberMembership = HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $memberUser->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        Sanctum::actingAs($owner);

        // Last owner cannot demote themselves.
        $this->patchJson("/api/v1/households/{$household->uuid}/members/{$ownerMembership->id}", [
            'role' => 'member',
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['role']);

        // Last owner cannot leave/remove themselves.
        $this->deleteJson("/api/v1/households/{$household->uuid}/members/{$ownerMembership->id}")
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['member']);

        // Promote second member to owner.
        $this->patchJson("/api/v1/households/{$household->uuid}/members/{$memberMembership->id}", [
            'role' => 'owner',
        ])
            ->assertOk()
            ->assertJsonPath('data.role', 'owner');

        // Now original owner can leave safely because another owner remains.
        $this->deleteJson("/api/v1/households/{$household->uuid}/members/{$ownerMembership->id}")
            ->assertNoContent();

        $this->assertDatabaseMissing('household_members', ['id' => $ownerMembership->id]);
    }

    public function test_regular_member_can_leave_self_but_cannot_manage_others(): void
    {
        $owner = User::factory()->create();
        $memberA = User::factory()->create();
        $memberB = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Pine Villa');

        $membershipA = HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $memberA->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        $membershipB = HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $memberB->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        Sanctum::actingAs($memberA);

        // Member A can view members list.
        $this->getJson("/api/v1/households/{$household->uuid}/members")
            ->assertOk()
            ->assertJsonCount(3, 'data');

        // Member A cannot change Member B's role or remove Member B.
        $this->patchJson("/api/v1/households/{$household->uuid}/members/{$membershipB->id}", [
            'role' => 'owner',
        ])->assertForbidden();

        $this->deleteJson("/api/v1/households/{$household->uuid}/members/{$membershipB->id}")
            ->assertForbidden();

        // Member A can leave themselves.
        $this->deleteJson("/api/v1/households/{$household->uuid}/members/{$membershipA->id}")
            ->assertNoContent();

        // After leaving, Member A loses access to the household.
        $this->getJson("/api/v1/households/{$household->uuid}/members")
            ->assertForbidden();
    }

    public function test_cross_household_member_route_binding_returns_not_found(): void
    {
        $ownerA = User::factory()->create();
        $ownerB = User::factory()->create();

        $householdA = app(HouseholdService::class)->createHousehold($ownerA, 'House A');
        $householdB = app(HouseholdService::class)->createHousehold($ownerB, 'House B');
        $memberOfB = $householdB->members()->firstOrFail();

        Sanctum::actingAs($ownerA);

        $this->deleteJson("/api/v1/households/{$householdA->uuid}/members/{$memberOfB->id}")
            ->assertNotFound();
    }
}
