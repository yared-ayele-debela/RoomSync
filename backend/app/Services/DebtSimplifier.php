<?php

namespace App\Services;

use InvalidArgumentException;

class DebtSimplifier
{
    /**
     * Simplifies integer-cent net balances into a deterministic list of suggested transfers.
     *
     * Positive balance = creditor (owed money).
     * Negative balance = debtor (owes money).
     * Sum of all balances must be 0.
     *
     * @param  array<int, int>  $netBalancesByUserId
     * @return list<array{from_user_id: int, to_user_id: int, amount_cents: int}>
     */
    public function simplify(array $netBalancesByUserId): array
    {
        $totalSum = array_sum($netBalancesByUserId);
        if ($totalSum !== 0) {
            throw new InvalidArgumentException(
                "Net balances must sum to 0 cents, got {$totalSum}.",
            );
        }

        /** @var list<array{user_id: int, amount: int}> $debtors */
        $debtors = [];
        /** @var list<array{user_id: int, amount: int}> $creditors */
        $creditors = [];

        foreach ($netBalancesByUserId as $userId => $balance) {
            if ($balance < 0) {
                $debtors[] = ['user_id' => $userId, 'amount' => -$balance];
            } elseif ($balance > 0) {
                $creditors[] = ['user_id' => $userId, 'amount' => $balance];
            }
        }

        $sortFn = static function (array $a, array $b): int {
            $amountCompare = $b['amount'] <=> $a['amount'];
            if ($amountCompare !== 0) {
                return $amountCompare;
            }

            return $a['user_id'] <=> $b['user_id'];
        };

        usort($debtors, $sortFn);
        usort($creditors, $sortFn);

        /** @var list<array{from_user_id: int, to_user_id: int, amount_cents: int}> $transfers */
        $transfers = [];

        // Pass 1: Match exact equal-amount debtor/creditor pairs to reduce hops.
        foreach ($debtors as $dIndex => $debtor) {
            foreach ($creditors as $cIndex => $creditor) {
                if ($debtor['amount'] === $creditor['amount']) {
                    $transfers[] = [
                        'from_user_id' => $debtor['user_id'],
                        'to_user_id' => $creditor['user_id'],
                        'amount_cents' => $debtor['amount'],
                    ];
                    unset($debtors[$dIndex], $creditors[$cIndex]);
                    break;
                }
            }
        }

        $debtors = array_values($debtors);
        $creditors = array_values($creditors);

        // Pass 2: Deterministic greedy settlement matching largest debtor with largest creditor.
        while ($debtors !== [] && $creditors !== []) {
            usort($debtors, $sortFn);
            usort($creditors, $sortFn);

            $debtor = $debtors[0];
            $creditor = $creditors[0];
            $transferAmount = min($debtor['amount'], $creditor['amount']);

            $transfers[] = [
                'from_user_id' => $debtor['user_id'],
                'to_user_id' => $creditor['user_id'],
                'amount_cents' => $transferAmount,
            ];

            $debtors[0]['amount'] -= $transferAmount;
            $creditors[0]['amount'] -= $transferAmount;

            if ($debtors[0]['amount'] === 0) {
                array_shift($debtors);
            }
            if ($creditors[0]['amount'] === 0) {
                array_shift($creditors);
            }
        }

        usort($transfers, static function (array $a, array $b): int {
            $amountCompare = $b['amount_cents'] <=> $a['amount_cents'];
            if ($amountCompare !== 0) {
                return $amountCompare;
            }
            $fromCompare = $a['from_user_id'] <=> $b['from_user_id'];
            if ($fromCompare !== 0) {
                return $fromCompare;
            }

            return $a['to_user_id'] <=> $b['to_user_id'];
        });

        return $transfers;
    }
}
