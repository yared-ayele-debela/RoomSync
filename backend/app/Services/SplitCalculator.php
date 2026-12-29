<?php

namespace App\Services;

use App\Enums\SplitType;
use Illuminate\Validation\ValidationException;

class SplitCalculator
{
    public const TOTAL_BASIS_POINTS = 10000;

    /**
     * Calculate exact integer-cent splits for an expense without floating-point arithmetic.
     *
     * @param  list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>  $rawSplits
     * @return list<array{user_id: int, amount_cents: int, percentage_bps: int|null}>
     */
    public function calculate(
        SplitType $splitType,
        int $totalAmountCents,
        array $rawSplits,
    ): array {
        if ($totalAmountCents < 1) {
            throw ValidationException::withMessages([
                'amount_cents' => ['Expense amount must be at least 1 cent.'],
            ]);
        }

        if ($rawSplits === []) {
            throw ValidationException::withMessages([
                'splits' => ['At least one participant is required.'],
            ]);
        }

        $seenUserIds = [];
        foreach ($rawSplits as $split) {
            $userId = $split['user_id'];
            if (isset($seenUserIds[$userId])) {
                throw ValidationException::withMessages([
                    'splits' => ['Duplicate participants are not allowed in expense splits.'],
                ]);
            }
            $seenUserIds[$userId] = true;
        }

        return match ($splitType) {
            SplitType::Equal => $this->calculateEqual($totalAmountCents, $rawSplits),
            SplitType::Custom => $this->calculateCustom($totalAmountCents, $rawSplits),
            SplitType::Percentage => $this->calculatePercentage($totalAmountCents, $rawSplits),
        };
    }

    /**
     * @param  list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>  $rawSplits
     * @return list<array{user_id: int, amount_cents: int, percentage_bps: int|null}>
     */
    private function calculateEqual(int $totalAmountCents, array $rawSplits): array
    {
        $userIds = array_map(static fn (array $split): int => $split['user_id'], $rawSplits);
        sort($userIds);

        $count = count($userIds);
        $baseAmount = intdiv($totalAmountCents, $count);
        $remainder = $totalAmountCents % $count;

        $calculated = [];
        foreach ($userIds as $index => $userId) {
            $calculated[] = [
                'user_id' => $userId,
                'amount_cents' => $baseAmount + ($index < $remainder ? 1 : 0),
                'percentage_bps' => null,
            ];
        }

        return $calculated;
    }

    /**
     * @param  list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>  $rawSplits
     * @return list<array{user_id: int, amount_cents: int, percentage_bps: int|null}>
     */
    private function calculateCustom(int $totalAmountCents, array $rawSplits): array
    {
        $sum = 0;
        $calculated = [];

        foreach ($rawSplits as $split) {
            $amount = $split['amount_cents'] ?? null;
            if (! is_int($amount) || $amount < 0) {
                throw ValidationException::withMessages([
                    'splits' => ['Each custom split must specify a non-negative integer amount_cents.'],
                ]);
            }

            $sum += $amount;
            $calculated[] = [
                'user_id' => $split['user_id'],
                'amount_cents' => $amount,
                'percentage_bps' => null,
            ];
        }

        if ($sum !== $totalAmountCents) {
            throw ValidationException::withMessages([
                'splits' => [
                    "Custom split amounts ({$sum} cents) must equal the expense total ({$totalAmountCents} cents).",
                ],
            ]);
        }

        usort($calculated, static fn (array $a, array $b): int => $a['user_id'] <=> $b['user_id']);

        return $calculated;
    }

    /**
     * Converts integer basis points (100.00% = 10000) into integer cents using
     * the Largest Remainder Method (Hamilton method), tie-broken deterministically by user_id ASC.
     *
     * @param  list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>  $rawSplits
     * @return list<array{user_id: int, amount_cents: int, percentage_bps: int|null}>
     */
    private function calculatePercentage(int $totalAmountCents, array $rawSplits): array
    {
        $bpsSum = 0;
        $rows = [];

        foreach ($rawSplits as $split) {
            $bps = $split['percentage_bps'] ?? null;
            if (! is_int($bps) || $bps < 0 || $bps > self::TOTAL_BASIS_POINTS) {
                throw ValidationException::withMessages([
                    'splits' => ['Each percentage split must specify integer percentage_bps between 0 and 10000.'],
                ]);
            }

            $bpsSum += $bps;

            $numerator = $totalAmountCents * $bps;
            $floorCents = intdiv($numerator, self::TOTAL_BASIS_POINTS);
            $remainder = $numerator % self::TOTAL_BASIS_POINTS;

            $rows[] = [
                'user_id' => $split['user_id'],
                'percentage_bps' => $bps,
                'amount_cents' => $floorCents,
                'remainder' => $remainder,
            ];
        }

        if ($bpsSum !== self::TOTAL_BASIS_POINTS) {
            throw ValidationException::withMessages([
                'splits' => [
                    "Percentage splits must sum to 10000 basis points (100.00%), got {$bpsSum}.",
                ],
            ]);
        }

        $allocated = array_sum(array_column($rows, 'amount_cents'));
        $leftover = $totalAmountCents - $allocated;

        if ($leftover > 0) {
            usort($rows, static function (array $a, array $b): int {
                $remCompare = $b['remainder'] <=> $a['remainder'];
                if ($remCompare !== 0) {
                    return $remCompare;
                }

                return $a['user_id'] <=> $b['user_id'];
            });

            for ($i = 0; $i < $leftover; $i++) {
                $rows[$i]['amount_cents'] += 1;
            }
        }

        usort($rows, static fn (array $a, array $b): int => $a['user_id'] <=> $b['user_id']);

        return array_map(
            static fn (array $row): array => [
                'user_id' => $row['user_id'],
                'amount_cents' => $row['amount_cents'],
                'percentage_bps' => $row['percentage_bps'],
            ],
            $rows,
        );
    }
}
