<?php

namespace App\Services;

use App\Enums\BillStatus;
use App\Models\Bill;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

class BillReminderService
{
    public function __construct(private readonly ActivityService $activityService) {}

    /**
     * Dispatches at-most-once-per-day due-date reminders for pending bills within their remind window.
     */
    public function dispatchDueReminders(?Carbon $asOf = null): int
    {
        $now = ($asOf ?? now())->copy();
        $todayStart = $now->copy()->startOfDay();
        $maxLookahead = $todayStart->copy()->addDays(30)->toDateString();

        $candidates = Bill::query()
            ->with('household')
            ->where('status', BillStatus::Pending->value)
            ->whereDate('due_date', '<=', $maxLookahead)
            ->where(function ($query) use ($todayStart): void {
                $query->whereNull('last_reminded_at')
                    ->orWhere('last_reminded_at', '<', $todayStart);
            })
            ->get();

        $dispatched = 0;

        foreach ($candidates as $candidate) {
            $remindWindowStart = $candidate->due_date->copy()->startOfDay()->subDays($candidate->remind_days_before);
            if ($todayStart->lt($remindWindowStart)) {
                continue;
            }

            $didSend = DB::transaction(function () use ($candidate, $now, $todayStart): bool {
                $locked = Bill::query()
                    ->with('household')
                    ->where('id', $candidate->id)
                    ->where('status', BillStatus::Pending->value)
                    ->lockForUpdate()
                    ->first();

                if ($locked === null) {
                    return false;
                }

                if ($locked->last_reminded_at !== null && $locked->last_reminded_at->gte($todayStart)) {
                    return false;
                }

                $locked->last_reminded_at = $now;
                $locked->save();

                $household = $locked->household;
                if ($household !== null) {
                    $isOverdue = $locked->due_date->copy()->startOfDay()->lt($todayStart);
                    $summary = $isOverdue
                        ? "Reminder: bill \"{$locked->title}\" is overdue (was due {$locked->due_date->toDateString()})"
                        : "Reminder: bill \"{$locked->title}\" is due on {$locked->due_date->toDateString()}";

                    $this->activityService->record(
                        household: $household,
                        actor: null,
                        type: 'bill.reminder',
                        summary: $summary,
                        subjectType: 'bill',
                        subjectUuid: $locked->uuid,
                        metadata: [
                            'due_date' => $locked->due_date->toDateString(),
                            'amount_cents' => $locked->amount_cents,
                            'is_overdue' => $isOverdue,
                        ],
                    );
                }

                return true;
            });

            if ($didSend) {
                $dispatched++;
            }
        }

        return $dispatched;
    }
}
