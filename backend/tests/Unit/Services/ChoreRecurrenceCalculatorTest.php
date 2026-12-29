<?php

namespace Tests\Unit\Services;

use App\Enums\RecurrenceRule;
use App\Services\ChoreRecurrenceCalculator;
use Illuminate\Support\Carbon;
use InvalidArgumentException;
use Tests\TestCase;

class ChoreRecurrenceCalculatorTest extends TestCase
{
    private ChoreRecurrenceCalculator $calculator;

    protected function setUp(): void
    {
        parent::setUp();
        $this->calculator = new ChoreRecurrenceCalculator;
    }

    public function test_returns_null_for_non_recurring_rule(): void
    {
        $this->assertNull(
            $this->calculator->nextDueDate(RecurrenceRule::None, 1, Carbon::parse('2026-12-29')),
        );
    }

    public function test_calculates_daily_weekly_biweekly_and_monthly_without_overflow(): void
    {
        $base = Carbon::parse('2027-01-31');

        $this->assertSame(
            '2027-02-02',
            $this->calculator->nextDueDate(RecurrenceRule::Daily, 2, $base)?->toDateString(),
        );
        $this->assertSame(
            '2027-02-07',
            $this->calculator->nextDueDate(RecurrenceRule::Weekly, 1, $base)?->toDateString(),
        );
        $this->assertSame(
            '2027-02-14',
            $this->calculator->nextDueDate(RecurrenceRule::Biweekly, 1, $base)?->toDateString(),
        );
        // Jan 31 + 1 month without overflow -> Feb 28 (never March 3)
        $this->assertSame(
            '2027-02-28',
            $this->calculator->nextDueDate(RecurrenceRule::Monthly, 1, $base)?->toDateString(),
        );
    }

    public function test_rejects_invalid_interval(): void
    {
        $this->expectException(InvalidArgumentException::class);

        $this->calculator->nextDueDate(RecurrenceRule::Daily, 0, Carbon::parse('2026-12-29'));
    }
}
