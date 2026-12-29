<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ShoppingTest extends TestCase
{
    use RefreshDatabase;

    public function test_members_can_manage_shared_shopping_lists_and_items(): void
    {
        $owner = User::factory()->create(['name' => 'Owner']);
        $member = User::factory()->create(['name' => 'Member']);
        $outsider = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Pine Flat', 'USD');
        $otherHousehold = app(HouseholdService::class)->createHousehold($outsider, 'Other Flat', 'USD');

        HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $member->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        // Owner creates a shopping list
        Sanctum::actingAs($owner);
        $listUuid = (string) $this->postJson("/api/v1/households/{$household->uuid}/shopping-lists", [
            'name' => 'Weekly Groceries',
        ])
            ->assertCreated()
            ->assertJsonPath('data.name', 'Weekly Groceries')
            ->assertJsonPath('data.items_count', 0)
            ->json('data.id');

        // Member adds items and checks one off
        Sanctum::actingAs($member);
        $milkUuid = (string) $this->postJson("/api/v1/households/{$household->uuid}/shopping-lists/{$listUuid}/items", [
            'name' => 'Oat Milk',
            'quantity' => '2 cartons',
            'notes' => 'Unsweetened',
        ])->assertCreated()->json('data.id');

        $breadUuid = (string) $this->postJson("/api/v1/households/{$household->uuid}/shopping-lists/{$listUuid}/items", [
            'name' => 'Sourdough Bread',
        ])->assertCreated()->json('data.id');

        $this->patchJson("/api/v1/households/{$household->uuid}/shopping-lists/{$listUuid}/items/{$milkUuid}", [
            'is_checked' => true,
        ])
            ->assertOk()
            ->assertJsonPath('data.is_checked', true)
            ->assertJsonPath('data.checked_by.id', $member->id);

        // List show returns unchecked items first + accurate counts
        $this->getJson("/api/v1/households/{$household->uuid}/shopping-lists/{$listUuid}")
            ->assertOk()
            ->assertJsonPath('data.items_count', 2)
            ->assertJsonPath('data.unchecked_items_count', 1)
            ->assertJsonPath('data.items.0.id', $breadUuid)
            ->assertJsonPath('data.items.1.id', $milkUuid);

        // Member can delete an item, but cannot delete a list created by Owner
        $this->deleteJson("/api/v1/households/{$household->uuid}/shopping-lists/{$listUuid}/items/{$milkUuid}")
            ->assertNoContent();
        $this->deleteJson("/api/v1/households/{$household->uuid}/shopping-lists/{$listUuid}")
            ->assertForbidden();

        // Outsider blocked + cross-household scoped route returns 404
        Sanctum::actingAs($outsider);
        $this->getJson("/api/v1/households/{$household->uuid}/shopping-lists")->assertForbidden();
        $this->getJson("/api/v1/households/{$otherHousehold->uuid}/shopping-lists/{$listUuid}")
            ->assertNotFound();

        // Owner deletes list
        Sanctum::actingAs($owner);
        $this->deleteJson("/api/v1/households/{$household->uuid}/shopping-lists/{$listUuid}")
            ->assertNoContent();
        $this->assertSoftDeleted('shopping_lists', ['uuid' => $listUuid]);
    }
}
