<?php

namespace Tests\Unit\Services;

use App\Enums\SplitType;
use App\Services\SplitCalculator;
use Illuminate\Validation\ValidationException;
use Tests\TestCase;

class SplitCalculatorTest extends TestCase
{
    private SplitCalculator $calculator;

    protected function setUp(): void
    {
        parent::setUp();
        $this->calculator = new SplitCalculator;
    }

    public function test_equal_split_distributes_remainder_deterministically_by_user_id(): void
    {
        $splits = $this->calculator->calculate(
            splitType: SplitType::Equal,
            totalAmountCents: 1000,
            rawSplits: [
                ['user_id' => 30],
                ['user_id' => 10],
                ['user_id' => 20],
            ],
        );

        $this->assertSame([
            ['user_id' => 10, 'amount_cents' => 334, 'percentage_bps' => null],
            ['user_id' => 20, 'amount_cents' => 333, 'percentage_bps' => null],
            ['user_id' => 30, 'amount_cents' => 333, 'percentage_bps' => null],
        ], $splits);
        $this->assertSame(1000, array_sum(array_column($splits, 'amount_cents')));
    }

    public function test_equal_split_handles_one_cent_across_multiple_members(): void
    {
        $splits = $this->calculator->calculate(
            splitType: SplitType::Equal,
            totalAmountCents: 1,
            rawSplits: [
                ['user_id' => 5],
                ['user_id' => 2],
            ],
        );

        $this->assertSame([
            ['user_id' => 2, 'amount_cents' => 1, 'percentage_bps' => null],
            ['user_id' => 5, 'amount_cents' => 0, 'percentage_bps' => null],
        ], $splits);
    }

    public function test_custom_split_validates_exact_total(): void
    {
        $splits = $this->calculator->calculate(
            splitType: SplitType::Custom,
            totalAmountCents: 2500,
            rawSplits: [
                ['user_id' => 2, 'amount_cents' => 1000],
                ['user_id' => 1, 'amount_cents' => 1500],
            ],
        );

        $this->assertSame([
            ['user_id' => 1, 'amount_cents' => 1500, 'percentage_bps' => null],
            ['user_id' => 2, 'amount_cents' => 1000, 'percentage_bps' => null],
        ], $splits);

        $this->expectException(ValidationException::class);

        $this->calculator->calculate(
            splitType: SplitType::Custom,
            totalAmountCents: 2500,
            rawSplits: [
                ['user_id' => 1, 'amount_cents' => 1500],
                ['user_id' => 2, 'amount_cents' => 999],
            ],
        );
    }

    public function test_percentage_split_uses_largest_remainder_in_pure_integers(): void
    {
        // 33.33% + 33.33% + 33.34% of $10.00 (1000 cents):
        // floor: 333, 333, 333 (sum 999), remainders: 3000, 3000, 4000 -> user 3 gets the leftover cent.
        $splits = $this->calculator->calculate(
            splitType: SplitType::Percentage,
            totalAmountCents: 1000,
            rawSplits: [
                ['user_id' => 1, 'percentage_bps' => 3333],
                ['user_id' => 2, 'percentage_bps' => 3333],
                ['user_id' => 3, 'percentage_bps' => 3334],
            ],
        );

        $this->assertSame([
            ['user_id' => 1, 'amount_cents' => 333, 'percentage_bps' => 3333],
            ['user_id' => 2, 'amount_cents' => 333, 'percentage_bps' => 3333],
            ['user_id' => 3, 'amount_cents' => 334, 'percentage_bps' => 3334],
        ], $splits);
        $this->assertSame(1000, array_sum(array_column($splits, 'amount_cents')));
    }

    public function test_percentage_split_rejects_sum_not_equal_to_10000_bps(): void
    {
        $this->expectException(ValidationException::class);

        $this->calculator->calculate(
            splitType: SplitType::Percentage,
            totalAmountCents: 1000,
            rawSplits: [
                ['user_id' => 1, 'percentage_bps' => 5000],
                ['user_id' => 2, 'percentage_bps' => 4999],
            ],
        );
    }

    public function test_duplicate_participants_are_rejected(): void
    {
        $this->expectException(ValidationException::class);

        $this->calculator->calculate(
            splitType: SplitType::Equal,
            totalAmountCents: 1000,
            rawSplits: [
                ['user_id' => 1],
                ['user_id' => 1],
            ],
        );
    }
}
