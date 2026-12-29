<?php

namespace Tests\Unit\Services;

use App\Services\DebtSimplifier;
use InvalidArgumentException;
use Tests\TestCase;

class DebtSimplifierTest extends TestCase
{
    private DebtSimplifier $simplifier;

    protected function setUp(): void
    {
        parent::setUp();
        $this->simplifier = new DebtSimplifier;
    }

    public function test_returns_empty_suggestions_when_everyone_is_settled(): void
    {
        $this->assertSame([], $this->simplifier->simplify([1 => 0, 2 => 0, 3 => 0]));
    }

    public function test_handles_three_way_rounding_split_deterministically(): void
    {
        // User 1 paid 1000 cents split equally (334, 333, 333) -> net: +666, -333, -333
        $transfers = $this->simplifier->simplify([
            3 => -333,
            1 => 666,
            2 => -333,
        ]);

        $this->assertSame([
            ['from_user_id' => 2, 'to_user_id' => 1, 'amount_cents' => 333],
            ['from_user_id' => 3, 'to_user_id' => 1, 'amount_cents' => 333],
        ], $transfers);
    }

    public function test_prefers_exact_pair_matches_to_minimize_transfers(): void
    {
        $transfers = $this->simplifier->simplify([
            1 => 500,
            2 => 300,
            3 => -500,
            4 => -300,
        ]);

        $this->assertSame([
            ['from_user_id' => 3, 'to_user_id' => 1, 'amount_cents' => 500],
            ['from_user_id' => 4, 'to_user_id' => 2, 'amount_cents' => 300],
        ], $transfers);
    }

    public function test_complex_multi_party_transfers_zero_out_all_balances(): void
    {
        $balances = [
            1 => 1234,
            2 => 567,
            3 => -801,
            4 => -650,
            5 => -350,
        ];

        $transfers = $this->simplifier->simplify($balances);

        $this->assertLessThanOrEqual(count($balances) - 1, count($transfers));

        $simulated = $balances;
        foreach ($transfers as $transfer) {
            $this->assertGreaterThan(0, $transfer['amount_cents']);
            $simulated[$transfer['from_user_id']] += $transfer['amount_cents'];
            $simulated[$transfer['to_user_id']] -= $transfer['amount_cents'];
        }

        foreach ($simulated as $remaining) {
            $this->assertSame(0, $remaining);
        }
    }

    public function test_throws_when_balances_do_not_sum_to_zero(): void
    {
        $this->expectException(InvalidArgumentException::class);

        $this->simplifier->simplify([
            1 => 100,
            2 => -99,
        ]);
    }
}
