<?php

namespace App\Services;

use App\Enums\ChoreStatus;
use App\Enums\RecurrenceRule;
use App\Models\Chore;
use App\Models\Household;
use App\Models\User;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class ChoreService
{
    public function __construct(
        private readonly ChoreRecurrenceCalculator $recurrenceCalculator,
        private readonly ActivityService $activityService,
    ) {}

    /**
     * @param  array{
     *     title: string,
     *     description?: string|null,
     *     assigned_to_user_id?: int|null,
     *     due_date?: string|null,
     *     recurrence_rule?: RecurrenceRule,
     *     recurrence_interval?: int,
     * }  $payload
     */
    public function createChore(
        Household $household,
        User $actor,
        array $payload,
    ): Chore {
        $assigneeId = $payload['assigned_to_user_id'] ?? null;
        if ($assigneeId !== null) {
            $this->assertHouseholdMember($household, $assigneeId);
        }

        $recurrenceRule = $payload['recurrence_rule'] ?? RecurrenceRule::None;
        $recurrenceInterval = $recurrenceRule === RecurrenceRule::None
            ? 1
            : max(1, $payload['recurrence_interval'] ?? 1);

        return DB::transaction(function () use (
            $household,
            $actor,
            $payload,
            $assigneeId,
            $recurrenceRule,
            $recurrenceInterval,
        ): Chore {
            $chore = Chore::create([
                'household_id' => $household->id,
                'created_by_user_id' => $actor->id,
                'assigned_to_user_id' => $assigneeId,
                'title' => trim($payload['title']),
                'description' => isset($payload['description']) && trim($payload['description']) !== ''
                    ? trim($payload['description'])
                    : null,
                'status' => ChoreStatus::Pending,
                'due_date' => isset($payload['due_date']) ? Carbon::parse($payload['due_date']) : null,
                'recurrence_rule' => $recurrenceRule,
                'recurrence_interval' => $recurrenceInterval,
            ]);

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'chore.created',
                summary: "{$actor->name} created chore \"{$chore->title}\"",
                subjectType: 'chore',
                subjectUuid: $chore->uuid,
                metadata: [
                    'assigned_to_user_id' => $chore->assigned_to_user_id,
                    'due_date' => $chore->due_date?->toDateString(),
                    'recurrence_rule' => $chore->recurrence_rule->value,
                ],
            );

            return $chore->load(['creator', 'assignee', 'completedBy']);
        });
    }

    /**
     * @param  array{
     *     title?: string,
     *     description?: string|null,
     *     assigned_to_user_id?: int|null,
     *     due_date?: string|null,
     *     recurrence_rule?: RecurrenceRule,
     *     recurrence_interval?: int,
     * }  $payload
     */
    public function updateChore(
        Household $household,
        User $actor,
        Chore $chore,
        array $payload,
    ): Chore {
        if (array_key_exists('assigned_to_user_id', $payload) && $payload['assigned_to_user_id'] !== null) {
            $this->assertHouseholdMember($household, $payload['assigned_to_user_id']);
        }

        return DB::transaction(function () use ($household, $actor, $chore, $payload): Chore {
            $locked = Chore::where('id', $chore->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if (array_key_exists('title', $payload)) {
                $locked->title = trim($payload['title']);
            }
            if (array_key_exists('description', $payload)) {
                $locked->description = $payload['description'] !== null && trim($payload['description']) !== ''
                    ? trim($payload['description'])
                    : null;
            }
            if (array_key_exists('assigned_to_user_id', $payload)) {
                $locked->assigned_to_user_id = $payload['assigned_to_user_id'];
            }
            if (array_key_exists('due_date', $payload)) {
                $locked->due_date = $payload['due_date'] !== null
                    ? Carbon::parse($payload['due_date'])
                    : null;
            }
            if (array_key_exists('recurrence_rule', $payload)) {
                $locked->recurrence_rule = $payload['recurrence_rule'];
            }
            if (array_key_exists('recurrence_interval', $payload)) {
                $locked->recurrence_interval = max(1, $payload['recurrence_interval']);
            }
            if ($locked->recurrence_rule === RecurrenceRule::None) {
                $locked->recurrence_interval = 1;
            }

            $locked->save();

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'chore.updated',
                summary: "{$actor->name} updated chore \"{$locked->title}\"",
                subjectType: 'chore',
                subjectUuid: $locked->uuid,
                metadata: [
                    'assigned_to_user_id' => $locked->assigned_to_user_id,
                    'due_date' => $locked->due_date?->toDateString(),
                ],
            );

            return $locked->load(['creator', 'assignee', 'completedBy']);
        });
    }

    /**
     * @return array{chore: Chore, next_chore: Chore|null}
     */
    public function completeChore(
        Household $household,
        User $actor,
        Chore $chore,
    ): array {
        return DB::transaction(function () use ($household, $actor, $chore): array {
            $locked = Chore::where('id', $chore->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if ($locked->isCompleted()) {
                throw ValidationException::withMessages([
                    'chore' => ['This chore is already completed.'],
                ]);
            }

            $locked->status = ChoreStatus::Completed;
            $locked->completed_at = now();
            $locked->completed_by_user_id = $actor->id;
            $locked->save();

            $nextChore = null;
            if ($locked->isRecurring()) {
                $nextDueDate = $this->recurrenceCalculator->nextDueDate(
                    rule: $locked->recurrence_rule,
                    interval: $locked->recurrence_interval,
                    baseDate: $locked->due_date,
                );

                $nextChore = Chore::create([
                    'household_id' => $locked->household_id,
                    'created_by_user_id' => $locked->created_by_user_id,
                    'assigned_to_user_id' => $locked->assigned_to_user_id,
                    'parent_chore_id' => $locked->parent_chore_id ?? $locked->id,
                    'title' => $locked->title,
                    'description' => $locked->description,
                    'status' => ChoreStatus::Pending,
                    'due_date' => $nextDueDate,
                    'recurrence_rule' => $locked->recurrence_rule,
                    'recurrence_interval' => $locked->recurrence_interval,
                ]);
                $nextChore->load(['creator', 'assignee', 'completedBy']);
            }

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'chore.completed',
                summary: "{$actor->name} completed chore \"{$locked->title}\"",
                subjectType: 'chore',
                subjectUuid: $locked->uuid,
                metadata: [
                    'next_chore_uuid' => $nextChore?->uuid,
                    'next_due_date' => $nextChore?->due_date?->toDateString(),
                ],
            );

            return [
                'chore' => $locked->load(['creator', 'assignee', 'completedBy']),
                'next_chore' => $nextChore,
            ];
        });
    }

    public function reopenChore(
        Household $household,
        User $actor,
        Chore $chore,
    ): Chore {
        return DB::transaction(function () use ($household, $actor, $chore): Chore {
            $locked = Chore::where('id', $chore->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if (! $locked->isCompleted()) {
                throw ValidationException::withMessages([
                    'chore' => ['This chore is already pending.'],
                ]);
            }

            $locked->status = ChoreStatus::Pending;
            $locked->completed_at = null;
            $locked->completed_by_user_id = null;
            $locked->save();

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'chore.reopened',
                summary: "{$actor->name} reopened chore \"{$locked->title}\"",
                subjectType: 'chore',
                subjectUuid: $locked->uuid,
            );

            return $locked->load(['creator', 'assignee', 'completedBy']);
        });
    }

    public function deleteChore(
        Household $household,
        User $actor,
        Chore $chore,
    ): void {
        DB::transaction(function () use ($household, $actor, $chore): void {
            $title = $chore->title;
            $uuid = $chore->uuid;
            $chore->delete();

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'chore.deleted',
                summary: "{$actor->name} deleted chore \"{$title}\"",
                subjectType: 'chore',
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
