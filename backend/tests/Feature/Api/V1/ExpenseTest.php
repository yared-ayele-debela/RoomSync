<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\Expense;
use App\Models\Household;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ExpenseTest extends TestCase
{
    use RefreshDatabase;

    /**
     * @return array{household: Household, owner: User, memberA: User, memberB: User}
     */
    private function seedHouseholdWithThreeMembers(): array
    {
        $owner = User::factory()->create(['name' => 'Owner']);
        $memberA = User::factory()->create(['name' => 'Member A']);
        $memberB = User::factory()->create(['name' => 'Member B']);

        $household = app(HouseholdService::class)->createHousehold($owner, 'Shared Flat', 'USD');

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

    public function test_member_can_create_equal_custom_and_percentage_expenses(): void
    {
        ['household' => $household, 'owner' => $owner, 'memberA' => $memberA, 'memberB' => $memberB] =
            $this->seedHouseholdWithThreeMembers();

        Sanctum::actingAs($memberA);

        // 1. Equal split (1000 cents / 3 -> 334, 333, 333)
        $equalResponse = $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $memberA->id,
            'title' => 'Groceries',
            'category' => 'Groceries',
            'amount_cents' => 1000,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $owner->id],
                ['user_id' => $memberA->id],
                ['user_id' => $memberB->id],
            ],
        ]);

        $equalResponse->assertCreated()
            ->assertJsonPath('data.title', 'Groceries')
            ->assertJsonPath('data.category', 'groceries')
            ->assertJsonPath('data.amount_cents', 1000)
            ->assertJsonPath('data.currency_code', 'USD')
            ->assertJsonCount(3, 'data.splits');

        /** @var list<array{amount_cents: int}> $equalSplits */
        $equalSplits = $equalResponse->json('data.splits');
        $this->assertSame(1000, array_sum(array_column($equalSplits, 'amount_cents')));

        // 2. Custom split
        $customResponse = $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $owner->id,
            'title' => 'Electric Bill',
            'category' => 'utilities',
            'amount_cents' => 5000,
            'split_type' => 'custom',
            'expense_date' => '2026-12-28',
            'splits' => [
                ['user_id' => $owner->id, 'amount_cents' => 3000],
                ['user_id' => $memberA->id, 'amount_cents' => 2000],
            ],
        ]);

        $customResponse->assertCreated()
            ->assertJsonPath('data.split_type', 'custom')
            ->assertJsonCount(2, 'data.splits');

        // 3. Percentage split (basis points)
        $pctResponse = $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $memberB->id,
            'title' => 'Internet',
            'amount_cents' => 4500,
            'split_type' => 'percentage',
            'expense_date' => '2026-12-27',
            'splits' => [
                ['user_id' => $owner->id, 'percentage_bps' => 5000],
                ['user_id' => $memberA->id, 'percentage_bps' => 2500],
                ['user_id' => $memberB->id, 'percentage_bps' => 2500],
            ],
        ]);

        $pctResponse->assertCreated()
            ->assertJsonPath('data.split_type', 'percentage');

        /** @var list<array{amount_cents: int}> $pctSplits */
        $pctSplits = $pctResponse->json('data.splits');
        $this->assertSame(4500, array_sum(array_column($pctSplits, 'amount_cents')));

        // List & category filter
        $this->getJson("/api/v1/households/{$household->uuid}/expenses")
            ->assertOk()
            ->assertJsonCount(3, 'data');

        $this->getJson("/api/v1/households/{$household->uuid}/expenses?category=utilities")
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.title', 'Electric Bill');
    }

    public function test_rejects_non_member_payer_or_participant_and_invalid_split_totals(): void
    {
        ['household' => $household, 'owner' => $owner, 'memberA' => $memberA] =
            $this->seedHouseholdWithThreeMembers();

        $outsider = User::factory()->create();

        Sanctum::actingAs($owner);

        // Non-member payer
        $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $outsider->id,
            'title' => 'Bad Payer',
            'amount_cents' => 1000,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [['user_id' => $owner->id]],
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['paid_by_user_id']);

        // Non-member split participant
        $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $owner->id,
            'title' => 'Bad Participant',
            'amount_cents' => 1000,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $owner->id],
                ['user_id' => $outsider->id],
            ],
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['splits']);

        // Custom split mismatch by 1 cent
        $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $owner->id,
            'title' => 'Bad Sum',
            'amount_cents' => 1000,
            'split_type' => 'custom',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $owner->id, 'amount_cents' => 500],
                ['user_id' => $memberA->id, 'amount_cents' => 499],
            ],
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['splits']);

        $this->assertDatabaseCount('expenses', 0);
        $this->assertDatabaseCount('expense_splits', 0);
    }

    public function test_idempotency_key_replays_identical_request_and_conflicts_on_mismatch(): void
    {
        ['household' => $household, 'owner' => $owner, 'memberA' => $memberA] =
            $this->seedHouseholdWithThreeMembers();

        Sanctum::actingAs($owner);

        $idempotencyKey = (string) Str::uuid();
        $payload = [
            'paid_by_user_id' => $owner->id,
            'title' => 'Coffee Beans',
            'amount_cents' => 1800,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $owner->id],
                ['user_id' => $memberA->id],
            ],
        ];

        $first = $this->withHeader('Idempotency-Key', $idempotencyKey)
            ->postJson("/api/v1/households/{$household->uuid}/expenses", $payload);

        $first->assertCreated();
        $createdId = (string) $first->json('data.id');

        // Exact replay returns 200 with same expense ID and no duplicate rows.
        $replay = $this->withHeader('Idempotency-Key', $idempotencyKey)
            ->postJson("/api/v1/households/{$household->uuid}/expenses", $payload);

        $replay->assertOk()
            ->assertHeader('X-Idempotent-Replay', 'true')
            ->assertJsonPath('data.id', $createdId);

        $this->assertDatabaseCount('expenses', 1);

        // Same key with modified payload returns 409 Conflict.
        $conflict = $this->withHeader('Idempotency-Key', $idempotencyKey)
            ->postJson("/api/v1/households/{$household->uuid}/expenses", [
                ...$payload,
                'amount_cents' => 2400,
            ]);

        $conflict->assertConflict()
            ->assertJsonPath('code', 'CONFLICT');
    }

    public function test_edit_delete_permissions_and_cross_household_isolation(): void
    {
        ['household' => $household, 'owner' => $owner, 'memberA' => $memberA, 'memberB' => $memberB] =
            $this->seedHouseholdWithThreeMembers();

        $outsider = User::factory()->create();
        $otherHousehold = app(HouseholdService::class)->createHousehold($outsider, 'Other House');

        // Member A creates an expense paid by Member A.
        Sanctum::actingAs($memberA);
        $created = $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $memberA->id,
            'title' => 'Snacks',
            'amount_cents' => 1200,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $memberA->id],
                ['user_id' => $memberB->id],
            ],
        ])->assertCreated();

        $expenseUuid = (string) $created->json('data.id');

        // Unrelated regular member (Member B) can view, but cannot edit or delete.
        Sanctum::actingAs($memberB);
        $this->getJson("/api/v1/households/{$household->uuid}/expenses/{$expenseUuid}")
            ->assertOk();
        $this->patchJson("/api/v1/households/{$household->uuid}/expenses/{$expenseUuid}", [
            'title' => 'Unauthorized Edit',
        ])->assertForbidden();
        $this->deleteJson("/api/v1/households/{$household->uuid}/expenses/{$expenseUuid}")
            ->assertForbidden();

        // Outsider cannot access household expenses, and scoped route under other household returns 404.
        Sanctum::actingAs($outsider);
        $this->getJson("/api/v1/households/{$household->uuid}/expenses")->assertForbidden();
        $this->getJson("/api/v1/households/{$otherHousehold->uuid}/expenses/{$expenseUuid}")
            ->assertNotFound();

        // Creator (Member A) can update amount and recalculate equal splits atomically.
        Sanctum::actingAs($memberA);
        $updated = $this->patchJson("/api/v1/households/{$household->uuid}/expenses/{$expenseUuid}", [
            'title' => 'Snacks & Drinks',
            'amount_cents' => 1500,
        ]);

        $updated->assertOk()
            ->assertJsonPath('data.title', 'Snacks & Drinks')
            ->assertJsonPath('data.amount_cents', 1500);

        /** @var list<array{amount_cents: int}> $updatedSplits */
        $updatedSplits = $updated->json('data.splits');
        $this->assertSame([750, 750], array_column($updatedSplits, 'amount_cents'));

        // Owner can delete the expense (soft delete).
        Sanctum::actingAs($owner);
        $this->deleteJson("/api/v1/households/{$household->uuid}/expenses/{$expenseUuid}")
            ->assertNoContent();

        $this->assertSoftDeleted('expenses', [
            'uuid' => $expenseUuid,
        ]);
        $this->assertSame(0, Expense::where('household_id', $household->id)->count());
    }
}
