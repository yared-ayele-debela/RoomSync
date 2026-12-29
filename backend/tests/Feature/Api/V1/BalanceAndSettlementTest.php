<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\Household;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class BalanceAndSettlementTest extends TestCase
{
    use RefreshDatabase;

    /**
     * @return array{household: Household, alice: User, bob: User, carol: User}
     */
    private function seedThreeMemberHousehold(): array
    {
        $alice = User::factory()->create(['name' => 'Alice']);
        $bob = User::factory()->create(['name' => 'Bob']);
        $carol = User::factory()->create(['name' => 'Carol']);

        $household = app(HouseholdService::class)->createHousehold($alice, 'Maple Flat', 'USD');

        foreach ([$bob, $carol] as $member) {
            HouseholdMember::create([
                'household_id' => $household->id,
                'user_id' => $member->id,
                'role' => HouseholdRole::Member,
                'joined_at' => now(),
            ]);
        }

        return [
            'household' => $household,
            'alice' => $alice,
            'bob' => $bob,
            'carol' => $carol,
        ];
    }

    public function test_balances_and_suggested_settlements_update_with_expenses_and_settlements(): void
    {
        ['household' => $household, 'alice' => $alice, 'bob' => $bob, 'carol' => $carol] =
            $this->seedThreeMemberHousehold();

        Sanctum::actingAs($alice);

        // Alice pays $10.00 (1000 cents) split equally: Alice 334, Bob 333, Carol 333
        // Net: Alice +666, Bob -333, Carol -333
        $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $alice->id,
            'title' => 'Groceries',
            'amount_cents' => 1000,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $alice->id],
                ['user_id' => $bob->id],
                ['user_id' => $carol->id],
            ],
        ])->assertCreated();

        // Bob pays $6.00 (600 cents) split equally between Bob (300) and Carol (300)
        // Cumulative Net: Alice +666, Bob -33, Carol -633
        $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $bob->id,
            'title' => 'Milk & Bread',
            'amount_cents' => 600,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $bob->id],
                ['user_id' => $carol->id],
            ],
        ])->assertCreated();

        $balanceResponse = $this->getJson("/api/v1/households/{$household->uuid}/balances");
        $balanceResponse->assertOk()
            ->assertJsonPath('data.currency_code', 'USD');

        /** @var list<array{user_id: int, net_balance_cents: int}> $balances */
        $balances = $balanceResponse->json('data.balances');
        $byUser = [];
        foreach ($balances as $row) {
            $byUser[$row['user_id']] = $row['net_balance_cents'];
        }

        $this->assertSame(666, $byUser[$alice->id]);
        $this->assertSame(-33, $byUser[$bob->id]);
        $this->assertSame(-633, $byUser[$carol->id]);
        $this->assertSame(0, array_sum($byUser));

        // Suggested settlements are computed dynamically and NOT persisted in settlements table.
        $balanceResponse->assertJsonCount(2, 'data.suggested_settlements')
            ->assertJsonPath('data.suggested_settlements.0.from_user_id', $carol->id)
            ->assertJsonPath('data.suggested_settlements.0.to_user_id', $alice->id)
            ->assertJsonPath('data.suggested_settlements.0.amount_cents', 633)
            ->assertJsonPath('data.suggested_settlements.1.from_user_id', $bob->id)
            ->assertJsonPath('data.suggested_settlements.1.to_user_id', $alice->id)
            ->assertJsonPath('data.suggested_settlements.1.amount_cents', 33);

        $this->assertDatabaseCount('settlements', 0);

        // Carol records a confirmed manual settlement of 633 cents to Alice.
        Sanctum::actingAs($carol);
        $settlementResponse = $this->postJson("/api/v1/households/{$household->uuid}/settlements", [
            'payer_user_id' => $carol->id,
            'payee_user_id' => $alice->id,
            'amount_cents' => 633,
            'note' => 'Paid in cash',
        ]);

        $settlementResponse->assertCreated()
            ->assertJsonPath('data.status', 'confirmed')
            ->assertJsonPath('data.amount_cents', 633)
            ->assertJsonPath('data.note', 'Paid in cash');

        $settlementId = (string) $settlementResponse->json('data.id');

        // After Carol's settlement, only Bob owes Alice 33 cents.
        $afterCarol = $this->getJson("/api/v1/households/{$household->uuid}/balances");
        $afterCarol->assertOk()
            ->assertJsonCount(1, 'data.suggested_settlements')
            ->assertJsonPath('data.suggested_settlements.0.from_user_id', $bob->id)
            ->assertJsonPath('data.suggested_settlements.0.to_user_id', $alice->id)
            ->assertJsonPath('data.suggested_settlements.0.amount_cents', 33);

        // Bob settles remaining 33 cents -> everyone settled up!
        Sanctum::actingAs($bob);
        $this->postJson("/api/v1/households/{$household->uuid}/settlements", [
            'payer_user_id' => $bob->id,
            'payee_user_id' => $alice->id,
            'amount_cents' => 33,
        ])->assertCreated();

        $this->getJson("/api/v1/households/{$household->uuid}/balances")
            ->assertOk()
            ->assertJsonCount(0, 'data.suggested_settlements');

        $this->getJson("/api/v1/households/{$household->uuid}/settlements")
            ->assertOk()
            ->assertJsonCount(2, 'data');

        // Deleting Carol's settlement restores Carol's -633 balance immediately.
        Sanctum::actingAs($alice);
        $this->deleteJson("/api/v1/households/{$household->uuid}/settlements/{$settlementId}")
            ->assertNoContent();

        $this->assertSoftDeleted('settlements', ['uuid' => $settlementId]);

        $this->getJson("/api/v1/households/{$household->uuid}/balances")
            ->assertOk()
            ->assertJsonCount(1, 'data.suggested_settlements')
            ->assertJsonPath('data.suggested_settlements.0.from_user_id', $carol->id)
            ->assertJsonPath('data.suggested_settlements.0.amount_cents', 633);
    }

    public function test_settlement_idempotency_permissions_and_validation(): void
    {
        ['household' => $household, 'alice' => $alice, 'bob' => $bob, 'carol' => $carol] =
            $this->seedThreeMemberHousehold();

        $outsider = User::factory()->create();
        $otherHousehold = app(HouseholdService::class)->createHousehold($outsider, 'Other Flat');

        // Unrelated member (Carol) cannot record a settlement between Alice and Bob.
        Sanctum::actingAs($carol);
        $this->postJson("/api/v1/households/{$household->uuid}/settlements", [
            'payer_user_id' => $bob->id,
            'payee_user_id' => $alice->id,
            'amount_cents' => 500,
        ])->assertForbidden();

        // Bob (payer) records a settlement with Idempotency-Key.
        Sanctum::actingAs($bob);
        $key = (string) Str::uuid();
        $payload = [
            'payer_user_id' => $bob->id,
            'payee_user_id' => $alice->id,
            'amount_cents' => 500,
            'note' => 'Cash handover',
        ];

        $first = $this->withHeader('Idempotency-Key', $key)
            ->postJson("/api/v1/households/{$household->uuid}/settlements", $payload);
        $first->assertCreated();
        $settlementId = (string) $first->json('data.id');

        // Exact replay -> 200 + header, no duplicate row.
        $this->withHeader('Idempotency-Key', $key)
            ->postJson("/api/v1/households/{$household->uuid}/settlements", $payload)
            ->assertOk()
            ->assertHeader('X-Idempotent-Replay', 'true')
            ->assertJsonPath('data.id', $settlementId);

        $this->assertDatabaseCount('settlements', 1);

        // Mismatched payload with same key -> 409 Conflict.
        $this->withHeader('Idempotency-Key', $key)
            ->postJson("/api/v1/households/{$household->uuid}/settlements", [
                ...$payload,
                'amount_cents' => 900,
            ])
            ->assertConflict()
            ->assertJsonPath('code', 'CONFLICT');

        // Self-settlement rejected.
        $this->postJson("/api/v1/households/{$household->uuid}/settlements", [
            'payer_user_id' => $bob->id,
            'payee_user_id' => $bob->id,
            'amount_cents' => 100,
        ])->assertUnprocessable()->assertJsonValidationErrors(['payee_user_id']);

        // Non-member payee rejected.
        $this->postJson("/api/v1/households/{$household->uuid}/settlements", [
            'payer_user_id' => $bob->id,
            'payee_user_id' => $outsider->id,
            'amount_cents' => 100,
        ])->assertUnprocessable()->assertJsonValidationErrors(['payee_user_id']);

        // Carol cannot delete Bob/Alice's settlement.
        Sanctum::actingAs($carol);
        $this->deleteJson("/api/v1/households/{$household->uuid}/settlements/{$settlementId}")
            ->assertForbidden();

        // Outsider cannot view balances/settlements, and scoped route under other household returns 404.
        Sanctum::actingAs($outsider);
        $this->getJson("/api/v1/households/{$household->uuid}/balances")->assertForbidden();
        $this->getJson("/api/v1/households/{$household->uuid}/settlements")->assertForbidden();
        $this->deleteJson("/api/v1/households/{$otherHousehold->uuid}/settlements/{$settlementId}")
            ->assertNotFound();
    }
}
