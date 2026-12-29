<?php

namespace App\Services;

use App\Enums\BillRecurrenceRule;
use Illuminate\Support\Carbon;
use InvalidArgumentException;

class BillRecurrenceCalculator
{
    public function nextDueDate(
        BillRecurrenceRule $rule,
        int $interval,
        Carbon $baseDate,
    ): ?Carbon {
        if ($rule === BillRecurrenceRule::None) {
            return null;
        }

        if ($interval < 1) {
            throw new InvalidArgumentException('Recurrence interval must be at least 1.');
        }

        $base = $baseDate->copy()->startOfDay();

        return match ($rule) {
            BillRecurrenceRule::Weekly => $base->addWeeks($interval),
            BillRecurrenceRule::Biweekly => $base->addWeeks(2 * $interval),
            BillRecurrenceRule::Monthly => $base->addMonthsNoOverflow($interval),
            BillRecurrenceRule::Yearly => $base->addYearsNoOverflow($interval),
        };
    }
}
