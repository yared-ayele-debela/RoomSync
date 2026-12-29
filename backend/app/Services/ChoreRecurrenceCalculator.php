<?php

namespace App\Services;

use App\Enums\RecurrenceRule;
use Illuminate\Support\Carbon;
use InvalidArgumentException;

class ChoreRecurrenceCalculator
{
    public function nextDueDate(
        RecurrenceRule $rule,
        int $interval = 1,
        ?Carbon $baseDate = null,
    ): ?Carbon {
        if ($rule === RecurrenceRule::None) {
            return null;
        }

        if ($interval < 1) {
            throw new InvalidArgumentException('Recurrence interval must be at least 1.');
        }

        $base = ($baseDate ?? now())->copy()->startOfDay();

        return match ($rule) {
            RecurrenceRule::Daily => $base->addDays($interval),
            RecurrenceRule::Weekly => $base->addWeeks($interval),
            RecurrenceRule::Biweekly => $base->addWeeks(2 * $interval),
            RecurrenceRule::Monthly => $base->addMonthsNoOverflow($interval),
        };
    }
}
