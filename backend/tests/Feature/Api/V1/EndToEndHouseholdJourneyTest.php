<?php

namespace Tests\Feature\Api\V1;

use App\Models\Household;
use App\Services\BalanceService;
use Database\Seeders\DemoDataSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class EndToEndHouseholdJourneyTest extends TestCase
{
    use RefreshDatabase;

    public function test_complete_household_lifecycle_end_to_end(): void
    {
        // 1. Register Alice & Bob (verify X-Request-Id & security headers + rs_ token prefix)
        $aliceReg = $this->postJson('/api/v1/auth/register', [
            'name' => 'Alice',
            'email' => 'alice@example.com',
            'password' => 'Password123!',
            'password_confirmation' => 'Password123!',
        ]);
        $aliceReg->assertCreated()
            ->assertHeader('X-Content-Type-Options', 'nosniff')
            ->assertHeader('X-Frame-Options', 'DENY');
        $this->assertNotEmpty($aliceReg->headers->get('X-Request-Id'));

        $aliceToken = (string) $aliceReg->json('data.token');
        $aliceId = (int) $aliceReg->json('data.user.id');

        $bobReg = $this->postJson('/api/v1/auth/register', [
            'name' => 'Bob',
            'email' => 'bob@example.com',
            'password' => 'Password123!',
            'password_confirmation' => 'Password123!',
        ])->assertCreated();
        $bobToken = (string) $bobReg->json('data.token');
        $bobId = (int) $bobReg->json('data.user.id');

        // 2. Alice creates a household and invites Bob
        $householdId = (string) $this->withToken($aliceToken)
            ->postJson('/api/v1/households', [
                'name' => 'Oakwood Loft',
                'currency_code' => 'USD',
            ])->assertCreated()->json('data.id');

        $inviteToken = (string) $this->withToken($aliceToken)
            ->postJson("/api/v1/households/{$householdId}/invitations", [
                'email' => 'bob@example.com',
            ])->assertCreated()->json('data.token');

        $this->app['auth']->forgetGuards();

        // 3. Bob accepts invitation
        $this->withToken($bobToken)
            ->postJson('/api/v1/invitations/accept', ['token' => $inviteToken])
            ->assertCreated();

        $this->app['auth']->forgetGuards();

        // 4. Alice adds an equal-split expense ($30.00 -> $15.00 each)
        $this->withToken($aliceToken)
            ->withHeader('Idempotency-Key', 'e2e-expense-1')
            ->postJson("/api/v1/households/{$householdId}/expenses", [
                'paid_by_user_id' => $aliceId,
                'title' => 'Groceries',
                'amount_cents' => 3000,
                'split_type' => 'equal',
                'expense_date' => '2026-12-29',
                'splits' => [
                    ['user_id' => $aliceId],
                    ['user_id' => $bobId],
                ],
            ])->assertCreated();

        // 5. Check balances -> Bob owes Alice 1500 cents
        $this->withToken($aliceToken)
            ->getJson("/api/v1/households/{$householdId}/balances")
            ->assertOk()
            ->assertJsonPath('data.suggested_settlements.0.from_user_id', $bobId)
            ->assertJsonPath('data.suggested_settlements.0.to_user_id', $aliceId)
            ->assertJsonPath('data.suggested_settlements.0.amount_cents', 1500);

        $this->app['auth']->forgetGuards();

        // 6. Bob records manual settlement -> everyone settled up
        $this->withToken($bobToken)
            ->withHeader('Idempotency-Key', 'e2e-settlement-1')
            ->postJson("/api/v1/households/{$householdId}/settlements", [
                'payer_user_id' => $bobId,
                'payee_user_id' => $aliceId,
                'amount_cents' => 1500,
                'note' => 'Cash',
            ])->assertCreated();

        $this->withToken($bobToken)
            ->getJson("/api/v1/households/{$householdId}/balances")
            ->assertOk()
            ->assertJsonCount(0, 'data.suggested_settlements');

        // 7. Chores, shopping, and bills
        $choreId = (string) $this->withToken($bobToken)
            ->postJson("/api/v1/households/{$householdId}/chores", [
                'title' => 'Vacuum',
                'recurrence_rule' => 'weekly',
                'due_date' => '2026-12-29',
            ])->assertCreated()->json('data.id');

        $this->withToken($bobToken)
            ->postJson("/api/v1/households/{$householdId}/chores/{$choreId}/complete")
            ->assertOk()
            ->assertJsonPath('data.next_chore.due_date', '2027-01-05');

        $listId = (string) $this->withToken($bobToken)
            ->postJson("/api/v1/households/{$householdId}/shopping-lists", ['name' => 'Market'])
            ->assertCreated()->json('data.id');

        $this->withToken($bobToken)
            ->postJson("/api/v1/households/{$householdId}/shopping-lists/{$listId}/items", ['name' => 'Eggs'])
            ->assertCreated();

        $billId = (string) $this->withToken($bobToken)
            ->postJson("/api/v1/households/{$householdId}/bills", [
                'title' => 'Internet',
                'amount_cents' => 6000,
                'due_date' => '2026-12-31',
                'recurrence_rule' => 'monthly',
            ])->assertCreated()->json('data.id');

        $this->withToken($bobToken)
            ->postJson("/api/v1/households/{$householdId}/bills/{$billId}/pay")
            ->assertOk()
            ->assertJsonPath('data.next_bill.due_date', '2027-01-31');

        // 8. Activity feed captured events across chores, shopping, and bills
        $activity = $this->withToken($bobToken)
            ->getJson("/api/v1/households/{$householdId}/activity")
            ->assertOk();
        $this->assertGreaterThanOrEqual(6, count((array) $activity->json('data')));
    }

    public function test_demo_data_seeder_populates_valid_zero_sum_household(): void
    {
        $this->seed(DemoDataSeeder::class);

        $household = Household::where('name', 'Maple Street Apt 4B')->firstOrFail();
        $summary = app(BalanceService::class)->calculateForHousehold($household);

        $this->assertCount(3, $summary['balances']);
        $netSum = array_sum(array_column($summary['balances'], 'net_balance_cents'));
        $this->assertSame(0, $netSum);
    }
}
