<?php

namespace Tests\Unit\Services;

use App\Enums\BillRecurrenceRule;
use App\Services\BillRecurrenceCalculator;
use Illuminate\Support\Carbon;
use Tests\TestCase;

class BillRecurrenceCalculatorTest extends TestCase
{
    public function test_calculates_weekly_biweekly_monthly_and_yearly_without_overflow(): void
    {
        $calculator = new BillRecurrenceCalculator;

        $this->assertNull(
            $calculator->nextDueDate(BillRecurrenceRule::None, 1, Carbon::parse('2027-01-31')),
        );
        $this->assertSame(
            '2027-02-07',
            $calculator->nextDueDate(BillRecurrenceRule::Weekly, 1, Carbon::parse('2027-01-31'))?->toDateString(),
        );
        $this->assertSame(
            '2027-02-14',
            $calculator->nextDueDate(BillRecurrenceRule::Biweekly, 1, Carbon::parse('2027-01-31'))?->toDateString(),
        );
        $this->assertSame(
            '2027-02-28',
            $calculator->nextDueDate(BillRecurrenceRule::Monthly, 1, Carbon::parse('2027-01-31'))?->toDateString(),
        );
        // Leap day + 1 year without overflow -> Feb 28
        $this->assertSame(
            '2029-02-28',
            $calculator->nextDueDate(BillRecurrenceRule::Yearly, 1, Carbon::parse('2028-02-29'))?->toDateString(),
        );
    }
}
