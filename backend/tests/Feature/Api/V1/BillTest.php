<?php

namespace Tests\Feature\Api\V1;

use App\Enums\HouseholdRole;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\BillReminderService;
use App\Services\HouseholdService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class BillTest extends TestCase
{
    use RefreshDatabase;

    public function test_recurring_bill_pay_spawns_next_occurrence_and_reminders_are_idempotent(): void
    {
        $owner = User::factory()->create(['name' => 'Owner']);
        $member = User::factory()->create(['name' => 'Member']);
        $outsider = User::factory()->create();

        $household = app(HouseholdService::class)->createHousehold($owner, 'Cedar Flat', 'USD');
        HouseholdMember::create([
            'household_id' => $household->id,
            'user_id' => $member->id,
            'role' => HouseholdRole::Member,
            'joined_at' => now(),
        ]);

        Sanctum::actingAs($owner);

        // Non-member assignee rejected
        $this->postJson("/api/v1/households/{$household->uuid}/bills", [
            'title' => 'Bad Assignee Bill',
            'amount_cents' => 5000,
            'due_date' => now()->addDays(2)->toDateString(),
            'assigned_to_user_id' => $outsider->id,
        ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['assigned_to_user_id']);

        // Monthly recurring bill due in 2 days (within 3-day reminder window -> due_soon)
        $dueDate = now()->addDays(2)->toDateString();
        $billResponse = $this->postJson("/api/v1/households/{$household->uuid}/bills", [
            'title' => 'Internet Service',
            'vendor' => 'FiberCo',
            'amount_cents' => 6500,
            'due_date' => $dueDate,
            'assigned_to_user_id' => $member->id,
            'recurrence_rule' => 'monthly',
            'recurrence_interval' => 1,
            'remind_days_before' => 3,
        ]);

        $billResponse->assertCreated()
            ->assertJsonPath('data.amount_cents', 6500)
            ->assertJsonPath('data.display_status', 'due_soon')
            ->assertJsonPath('data.is_due_soon', true);

        $billUuid = (string) $billResponse->json('data.id');

        // Due soon filter matches
        $this->getJson("/api/v1/households/{$household->uuid}/bills?due_soon=1")
            ->assertOk()
            ->assertJsonCount(1, 'data');

        // Dispatch reminders twice on the same day -> sends once, second call is 0 (idempotent).
        $reminderService = app(BillReminderService::class);
        $this->assertSame(1, $reminderService->dispatchDueReminders());
        $this->assertSame(0, $reminderService->dispatchDueReminders());

        $this->assertDatabaseHas('activity_events', [
            'household_id' => $household->id,
            'type' => 'bill.reminder',
            'subject_uuid' => $billUuid,
        ]);

        // Member marks recurring bill as paid -> spawns next month's pending bill.
        Sanctum::actingAs($member);
        $payResponse = $this->postJson("/api/v1/households/{$household->uuid}/bills/{$billUuid}/pay");
        $payResponse->assertOk()
            ->assertJsonPath('data.bill.status', 'paid')
            ->assertJsonPath('data.bill.display_status', 'paid')
            ->assertJsonPath('data.next_bill.status', 'pending')
            ->assertJsonPath('data.next_bill.amount_cents', 6500)
            ->assertJsonPath(
                'data.next_bill.due_date',
                now()->addDays(2)->addMonthsNoOverflow(1)->toDateString(),
            );

        // Double-pay rejected
        $this->postJson("/api/v1/households/{$household->uuid}/bills/{$billUuid}/pay")
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['bill']);

        // Reopen works
        $this->postJson("/api/v1/households/{$household->uuid}/bills/{$billUuid}/reopen")
            ->assertOk()
            ->assertJsonPath('data.status', 'pending');

        // Outsider forbidden
        Sanctum::actingAs($outsider);
        $this->getJson("/api/v1/households/{$household->uuid}/bills")->assertForbidden();
    }
}
