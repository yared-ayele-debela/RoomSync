<?php

namespace App\Services;

use App\Enums\BillRecurrenceRule;
use App\Enums\BillStatus;
use App\Models\Bill;
use App\Models\Household;
use App\Models\User;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class BillService
{
    public function __construct(
        private readonly BillRecurrenceCalculator $recurrenceCalculator,
        private readonly ActivityService $activityService,
    ) {}

    /**
     * @param  array{
     *     title: string,
     *     vendor?: string|null,
     *     notes?: string|null,
     *     amount_cents: int,
     *     due_date: string,
     *     assigned_to_user_id?: int|null,
     *     recurrence_rule?: BillRecurrenceRule,
     *     recurrence_interval?: int,
     *     remind_days_before?: int,
     * }  $payload
     */
    public function createBill(Household $household, User $actor, array $payload): Bill
    {
        $assigneeId = $payload['assigned_to_user_id'] ?? null;
        if ($assigneeId !== null) {
            $this->assertHouseholdMember($household, $assigneeId);
        }

        $rule = $payload['recurrence_rule'] ?? BillRecurrenceRule::None;
        $interval = $rule === BillRecurrenceRule::None
            ? 1
            : max(1, $payload['recurrence_interval'] ?? 1);

        return DB::transaction(function () use ($household, $actor, $payload, $assigneeId, $rule, $interval): Bill {
            $bill = Bill::create([
                'household_id' => $household->id,
                'created_by_user_id' => $actor->id,
                'assigned_to_user_id' => $assigneeId,
                'title' => trim($payload['title']),
                'vendor' => isset($payload['vendor']) && trim($payload['vendor']) !== ''
                    ? trim($payload['vendor'])
                    : null,
                'notes' => isset($payload['notes']) && trim($payload['notes']) !== ''
                    ? trim($payload['notes'])
                    : null,
                'amount_cents' => $payload['amount_cents'],
                'currency_code' => $household->currency_code,
                'due_date' => Carbon::parse($payload['due_date']),
                'status' => BillStatus::Pending,
                'recurrence_rule' => $rule,
                'recurrence_interval' => $interval,
                'remind_days_before' => $payload['remind_days_before'] ?? 3,
            ]);

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'bill.created',
                summary: "{$actor->name} added bill \"{$bill->title}\" due {$bill->due_date->toDateString()}",
                subjectType: 'bill',
                subjectUuid: $bill->uuid,
                metadata: [
                    'amount_cents' => $bill->amount_cents,
                    'due_date' => $bill->due_date->toDateString(),
                ],
            );

            return $bill->load(['creator', 'assignee', 'paidBy']);
        });
    }

    /**
     * @param  array{
     *     title?: string,
     *     vendor?: string|null,
     *     notes?: string|null,
     *     amount_cents?: int,
     *     due_date?: string,
     *     assigned_to_user_id?: int|null,
     *     recurrence_rule?: BillRecurrenceRule,
     *     recurrence_interval?: int,
     *     remind_days_before?: int,
     * }  $payload
     */
    public function updateBill(Household $household, User $actor, Bill $bill, array $payload): Bill
    {
        if (array_key_exists('assigned_to_user_id', $payload) && $payload['assigned_to_user_id'] !== null) {
            $this->assertHouseholdMember($household, $payload['assigned_to_user_id']);
        }

        return DB::transaction(function () use ($household, $actor, $bill, $payload): Bill {
            $locked = Bill::where('id', $bill->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if (array_key_exists('title', $payload)) {
                $locked->title = trim($payload['title']);
            }
            if (array_key_exists('vendor', $payload)) {
                $locked->vendor = $payload['vendor'] !== null && trim($payload['vendor']) !== ''
                    ? trim($payload['vendor'])
                    : null;
            }
            if (array_key_exists('notes', $payload)) {
                $locked->notes = $payload['notes'] !== null && trim($payload['notes']) !== ''
                    ? trim($payload['notes'])
                    : null;
            }
            if (array_key_exists('amount_cents', $payload)) {
                $locked->amount_cents = $payload['amount_cents'];
            }
            if (array_key_exists('due_date', $payload)) {
                $locked->due_date = Carbon::parse($payload['due_date']);
            }
            if (array_key_exists('assigned_to_user_id', $payload)) {
                $locked->assigned_to_user_id = $payload['assigned_to_user_id'];
            }
            if (array_key_exists('recurrence_rule', $payload)) {
                $locked->recurrence_rule = $payload['recurrence_rule'];
            }
            if (array_key_exists('recurrence_interval', $payload)) {
                $locked->recurrence_interval = max(1, $payload['recurrence_interval']);
            }
            if ($locked->recurrence_rule === BillRecurrenceRule::None) {
                $locked->recurrence_interval = 1;
            }
            if (array_key_exists('remind_days_before', $payload)) {
                $locked->remind_days_before = $payload['remind_days_before'];
            }

            $locked->save();

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'bill.updated',
                summary: "{$actor->name} updated bill \"{$locked->title}\"",
                subjectType: 'bill',
                subjectUuid: $locked->uuid,
            );

            return $locked->load(['creator', 'assignee', 'paidBy']);
        });
    }

    /**
     * Marks a bill as paid (manual status tracking; does not execute a bank transfer).
     *
     * @return array{bill: Bill, next_bill: Bill|null}
     */
    public function markPaid(Household $household, User $actor, Bill $bill): array
    {
        return DB::transaction(function () use ($household, $actor, $bill): array {
            $locked = Bill::where('id', $bill->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if ($locked->isPaid()) {
                throw ValidationException::withMessages([
                    'bill' => ['This bill is already marked as paid.'],
                ]);
            }

            $locked->status = BillStatus::Paid;
            $locked->paid_at = now();
            $locked->paid_by_user_id = $actor->id;
            $locked->save();

            $nextBill = null;
            if ($locked->isRecurring()) {
                $nextDueDate = $this->recurrenceCalculator->nextDueDate(
                    rule: $locked->recurrence_rule,
                    interval: $locked->recurrence_interval,
                    baseDate: $locked->due_date,
                );

                if ($nextDueDate !== null) {
                    $nextBill = Bill::create([
                        'household_id' => $locked->household_id,
                        'created_by_user_id' => $locked->created_by_user_id,
                        'assigned_to_user_id' => $locked->assigned_to_user_id,
                        'parent_bill_id' => $locked->parent_bill_id ?? $locked->id,
                        'title' => $locked->title,
                        'vendor' => $locked->vendor,
                        'notes' => $locked->notes,
                        'amount_cents' => $locked->amount_cents,
                        'currency_code' => $locked->currency_code,
                        'due_date' => $nextDueDate,
                        'status' => BillStatus::Pending,
                        'recurrence_rule' => $locked->recurrence_rule,
                        'recurrence_interval' => $locked->recurrence_interval,
                        'remind_days_before' => $locked->remind_days_before,
                    ]);
                    $nextBill->load(['creator', 'assignee', 'paidBy']);
                }
            }

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'bill.paid',
                summary: "{$actor->name} marked bill \"{$locked->title}\" as paid",
                subjectType: 'bill',
                subjectUuid: $locked->uuid,
                metadata: [
                    'amount_cents' => $locked->amount_cents,
                    'next_bill_uuid' => $nextBill?->uuid,
                    'next_due_date' => $nextBill?->due_date->toDateString(),
                ],
            );

            return [
                'bill' => $locked->load(['creator', 'assignee', 'paidBy']),
                'next_bill' => $nextBill,
            ];
        });
    }

    public function reopenBill(Household $household, User $actor, Bill $bill): Bill
    {
        return DB::transaction(function () use ($household, $actor, $bill): Bill {
            $locked = Bill::where('id', $bill->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if (! $locked->isPaid()) {
                throw ValidationException::withMessages([
                    'bill' => ['This bill is already pending.'],
                ]);
            }

            $locked->status = BillStatus::Pending;
            $locked->paid_at = null;
            $locked->paid_by_user_id = null;
            $locked->save();

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'bill.reopened',
                summary: "{$actor->name} reopened bill \"{$locked->title}\"",
                subjectType: 'bill',
                subjectUuid: $locked->uuid,
            );

            return $locked->load(['creator', 'assignee', 'paidBy']);
        });
    }

    public function deleteBill(Household $household, User $actor, Bill $bill): void
    {
        DB::transaction(function () use ($household, $actor, $bill): void {
            $title = $bill->title;
            $uuid = $bill->uuid;
            $bill->delete();

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'bill.deleted',
                summary: "{$actor->name} deleted bill \"{$title}\"",
                subjectType: 'bill',
                subjectUuid: $uuid,
            );
        });
    }

    private function assertHouseholdMember(Household $household, int $userId): void
    {
        $exists = $household->members()
            ->where('user_id', $userId)
            ->exists();

        if (! $exists) {
            throw ValidationException::withMessages([
                'assigned_to_user_id' => ['The assignee must be a member of this household.'],
            ]);
        }
    }
}
