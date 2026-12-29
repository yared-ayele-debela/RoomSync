<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Events\HouseholdUpdated;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Broadcast;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Laravel\Sanctum\Sanctum;
use RuntimeException;
use Tests\TestCase;

class RealtimeBroadcastTest extends TestCase
{
    use RefreshDatabase;

    public function test_private_household_channel_authorizes_members_only(): void
    {
        Config::set('broadcasting.default', 'reverb');
        Config::set('broadcasting.connections.reverb.key', 'test-key');
        Config::set('broadcasting.connections.reverb.secret', 'test-secret');
        Config::set('broadcasting.connections.reverb.app_id', 'test-app');
        Broadcast::forgetDrivers();
        require base_path('routes/channels.php');

        $owner = User::factory()->create();
        $member = User::factory()->create();
        $outsider = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Realtime Flat', 'USD');
        HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $member->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        $payload = [
            'socket_id' => '12345.67890',
            'channel_name' => "private-household.{$household->uuid}",
        ];

        // Unauthenticated -> 401
        $this->postJson('/api/v1/broadcasting/auth', $payload)->assertUnauthorized();

        // Non-member -> 403
        Sanctum::actingAs($outsider);
        $this->postJson('/api/v1/broadcasting/auth', $payload)->assertForbidden();

        // Member -> 200 with auth signature
        Sanctum::actingAs($member);
        $this->postJson('/api/v1/broadcasting/auth', $payload)
            ->assertOk()
            ->assertJsonStructure(['auth']);
    }

    public function test_domain_writes_broadcast_minimal_event_after_commit_only(): void
    {
        Event::fake([HouseholdUpdated::class]);

        $owner = User::factory()->create();
        $member = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Sync House', 'USD');
        HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $member->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        Sanctum::actingAs($owner);

        // Creating an expense dispatches HouseholdUpdated with minimal payload.
        $expenseUuid = (string) $this->postJson("/api/v1/households/{$household->uuid}/expenses", [
            'paid_by_user_id' => $owner->id,
            'title' => 'Water Bill',
            'amount_cents' => 2000,
            'split_type' => 'equal',
            'expense_date' => '2026-12-29',
            'splits' => [
                ['user_id' => $owner->id],
                ['user_id' => $member->id],
            ],
        ])->assertCreated()->json('data.id');

        Event::assertDispatched(HouseholdUpdated::class, function (HouseholdUpdated $event) use ($household, $expenseUuid): bool {
            $payload = $event->broadcastWith();
            $channels = $event->broadcastOn();

            return $event->afterCommit === true
                && count($channels) === 1
                && $channels[0]->name === "private-household.{$household->uuid}"
                && $event->broadcastAs() === 'household.updated'
                && array_keys($payload) === ['household_id', 'domain', 'action', 'subject_id', 'occurred_at']
                && $payload['household_id'] === $household->uuid
                && $payload['domain'] === 'expenses'
                && $payload['action'] === 'created'
                && $payload['subject_id'] === $expenseUuid;
        });

        // Creating a chore also dispatches via ActivityService after commit.
        $this->postJson("/api/v1/households/{$household->uuid}/chores", [
            'title' => 'Mop floor',
        ])->assertCreated();

        Event::assertDispatched(HouseholdUpdated::class, fn (HouseholdUpdated $event): bool => $event->domain === 'chore' && $event->action === 'created');
    }

    public function test_rolled_back_transaction_does_not_dispatch_broadcast_event(): void
    {
        Event::fake([HouseholdUpdated::class]);

        try {
            DB::transaction(function (): void {
                HouseholdUpdated::dispatchAfterCommit(
                    householdUuid: '00000000-0000-0000-0000-000000000001',
                    domain: 'expenses',
                    action: 'created',
                );

                throw new RuntimeException('Simulated rollback');
            });
        } catch (RuntimeException) {
            // Expected rollback.
        }

        Event::assertNotDispatched(HouseholdUpdated::class);
    }
}
