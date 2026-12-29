<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\Household;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ChoreTest extends TestCase
{
    use RefreshDatabase;

    /**
     * @return array{household: Household, owner: User, memberA: User, memberB: User}
     */
    private function seedHousehold(): array
    {
        $owner = User::factory()->create(['name' => 'Owner']);
        $memberA = User::factory()->create(['name' => 'Alice']);
        $memberB = User::factory()->create(['name' => 'Bob']);

        $household = app(HouseholdService::class)->createHousehold($owner, 'Elm House', 'USD');

        foreach ([$memberA, $memberB] as $member) {
            HouseholdMember::create([
                'household_id' => $household->id,
                'user_id' => $member->id,
                'role' => HouseholdRole::Member,
                'joined_at' => now(),
            ]);
        }

        return [
            'household' => $household,
            'owner' => $owner,
            'memberA' => $memberA,
            'memberB' => $memberB,
        ];
    }

    public function test_recurring_chore_completion_spawns_next_occurrence_and_logs_activity(): void
    {
        ['household' => $household, 'owner' => $owner, 'memberA' => $memberA] = $this->seedHousehold();

        Sanctum::actingAs($owner);

        $createResponse = $this->postJson("/api/v1/households/{$household->uuid}/chores", [
            'title' => 'Take out trash',
            'description' => 'Curbside pickup every week',
            'assigned_to_user_id' => $memberA->id,
            'due_date' => '2026-12-29',
            'recurrence_rule' => 'weekly',
            'recurrence_interval' => 1,
        ]);

        $createResponse->assertCreated()
            ->assertJsonPath('data.title', 'Take out trash')
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.assigned_to_user_id', $memberA->id)
            ->assertJsonPath('data.recurrence_rule', 'weekly');

        $choreUuid = (string) $createResponse->json('data.id');

        // Member A completes the recurring chore -> next pending chore spawned for +1 week.
        Sanctum::actingAs($memberA);

        $completeResponse = $this->postJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}/complete");
        $completeResponse->assertOk()
            ->assertJsonPath('data.chore.status', 'completed')
            ->assertJsonPath('data.chore.completed_by_user_id', $memberA->id)
            ->assertJsonPath('data.next_chore.status', 'pending')
            ->assertJsonPath('data.next_chore.due_date', '2027-01-05')
            ->assertJsonPath('data.next_chore.assigned_to_user_id', $memberA->id);

        // Completing the same chore a second time fails (prevents duplicate spawns).
        $this->postJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}/complete")
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['chore']);

        // Reopen completed chore
        $this->postJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}/reopen")
            ->assertOk()
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.completed_at', null);

        // Activity feed recorded created, completed, and reopened events.
        $activityResponse = $this->getJson("/api/v1/households/{$household->uuid}/activity");
        $activityResponse->assertOk()
            ->assertJsonCount(3, 'data')
            ->assertJsonPath('data.0.type', 'chore.reopened')
            ->assertJsonPath('data.1.type', 'chore.completed')
            ->assertJsonPath('data.2.type', 'chore.created');
    }

    public function test_chore_filters_status_assignee_and_overdue(): void
    {
        ['household' => $household, 'memberA' => $memberA, 'memberB' => $memberB] = $this->seedHousehold();

        Sanctum::actingAs($memberA);

        // Overdue pending chore assigned to Member A
        $this->postJson("/api/v1/households/{$household->uuid}/chores", [
            'title' => 'Clean kitchen',
            'assigned_to_user_id' => $memberA->id,
            'due_date' => now()->subDays(2)->toDateString(),
        ])->assertCreated();

        // Unassigned upcoming chore
        $unassignedUuid = (string) $this->postJson("/api/v1/households/{$household->uuid}/chores", [
            'title' => 'Water plants',
            'due_date' => now()->addDays(3)->toDateString(),
        ])->assertCreated()->json('data.id');

        // Completed chore assigned to Member B
        $completedUuid = (string) $this->postJson("/api/v1/households/{$household->uuid}/chores", [
            'title' => 'Vacuum hallway',
            'assigned_to_user_id' => $memberB->id,
        ])->assertCreated()->json('data.id');
        $this->postJson("/api/v1/households/{$household->uuid}/chores/{$completedUuid}/complete")
            ->assertOk();

        $this->getJson("/api/v1/households/{$household->uuid}/chores?status=pending")
            ->assertOk()
            ->assertJsonCount(2, 'data');

        $this->getJson("/api/v1/households/{$household->uuid}/chores?status=completed")
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.title', 'Vacuum hallway');

        $this->getJson("/api/v1/households/{$household->uuid}/chores?assigned_to=me")
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.title', 'Clean kitchen')
            ->assertJsonPath('data.0.is_overdue', true);

        $this->getJson("/api/v1/households/{$household->uuid}/chores?assigned_to=unassigned")
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $unassignedUuid);

        $this->getJson("/api/v1/households/{$household->uuid}/chores?overdue=1")
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.title', 'Clean kitchen');
    }

    public function test_chore_membership_validation_permissions_and_cross_household_isolation(): void
    {
        ['household' => $household, 'owner' => $owner, 'memberA' => $memberA, 'memberB' => $memberB] = $this->seedHousehold();

        $outsider = User::factory()->create();
        $otherHousehold = app(HouseholdService::class)->createHousehold($outsider, 'Other House');

        // Cannot assign chore to non-member.
        Sanctum::actingAs($owner);
        $this->postJson("/api/v1/households/{$household->uuid}/chores", [
            'title' => 'Invalid Assignee',
            'assigned_to_user_id' => $outsider->id,
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['assigned_to_user_id']);

        // Member A creates a chore assigned to Member A.
        Sanctum::actingAs($memberA);
        $choreUuid = (string) $this->postJson("/api/v1/households/{$household->uuid}/chores", [
            'title' => 'Wash dishes',
            'assigned_to_user_id' => $memberA->id,
        ])->assertCreated()->json('data.id');

        // Unrelated Member B can view, but cannot edit or delete Member A's chore.
        Sanctum::actingAs($memberB);
        $this->getJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}")
            ->assertOk();
        $this->patchJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}", [
            'title' => 'Hijacked',
        ])->assertForbidden();
        $this->deleteJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}")
            ->assertForbidden();

        // Outsider cannot view chores or activity, and cross-household route returns 404.
        Sanctum::actingAs($outsider);
        $this->getJson("/api/v1/households/{$household->uuid}/chores")->assertForbidden();
        $this->getJson("/api/v1/households/{$household->uuid}/activity")->assertForbidden();
        $this->getJson("/api/v1/households/{$otherHousehold->uuid}/chores/{$choreUuid}")
            ->assertNotFound();

        // Owner can edit and delete the chore.
        Sanctum::actingAs($owner);
        $this->patchJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}", [
            'title' => 'Wash dishes & wipe counter',
        ])->assertOk()->assertJsonPath('data.title', 'Wash dishes & wipe counter');

        $this->deleteJson("/api/v1/households/{$household->uuid}/chores/{$choreUuid}")
            ->assertNoContent();

        $this->assertSoftDeleted('chores', ['uuid' => $choreUuid]);
    }
}
