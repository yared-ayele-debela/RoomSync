<?php

namespace App\Services;

use App\Enums\SettlementStatus;
use App\Models\Expense;
use App\Models\Household;
use App\Models\Settlement;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class BalanceService
{
    public function __construct(private readonly DebtSimplifier $debtSimplifier) {}

    /**
     * @return array{
     *     currency_code: string,
     *     balances: list<array{
     *         user_id: int,
     *         user: User|null,
     *         paid_cents: int,
     *         owed_cents: int,
     *         settlements_paid_cents: int,
     *         settlements_received_cents: int,
     *         net_balance_cents: int,
     *     }>,
     *     suggested_settlements: list<array{
     *         from_user_id: int,
     *         from_user: User|null,
     *         to_user_id: int,
     *         to_user: User|null,
     *         amount_cents: int,
     *     }>,
     * }
     */
    public function calculateForHousehold(Household $household): array
    {
        $paidByUser = $this->pluckIntMap(
            Expense::query()
                ->where('household_id', $household->id)
                ->selectRaw('paid_by_user_id as user_id, SUM(amount_cents) as total_cents')
                ->groupBy('paid_by_user_id')
                ->pluck('total_cents', 'user_id')
                ->all(),
        );

        $owedByUser = $this->pluckIntMap(
            DB::table('expense_splits')
                ->join('expenses', 'expenses.id', '=', 'expense_splits.expense_id')
                ->where('expenses.household_id', $household->id)
                ->whereNull('expenses.deleted_at')
                ->selectRaw('expense_splits.user_id as user_id, SUM(expense_splits.amount_cents) as total_cents')
                ->groupBy('expense_splits.user_id')
                ->pluck('total_cents', 'user_id')
                ->all(),
        );

        $settlementsPaidByUser = $this->pluckIntMap(
            Settlement::query()
                ->where('household_id', $household->id)
                ->where('status', SettlementStatus::Confirmed->value)
                ->selectRaw('payer_user_id as user_id, SUM(amount_cents) as total_cents')
                ->groupBy('payer_user_id')
                ->pluck('total_cents', 'user_id')
                ->all(),
        );

        $settlementsReceivedByUser = $this->pluckIntMap(
            Settlement::query()
                ->where('household_id', $household->id)
                ->where('status', SettlementStatus::Confirmed->value)
                ->selectRaw('payee_user_id as user_id, SUM(amount_cents) as total_cents')
                ->groupBy('payee_user_id')
                ->pluck('total_cents', 'user_id')
                ->all(),
        );

        /** @var list<int> $memberUserIds */
        $memberUserIds = $household->members()
            ->pluck('user_id')
            ->map(static fn (mixed $id): int => (int) $id)
            ->all();

        $allUserIds = array_values(array_unique([
            ...$memberUserIds,
            ...array_keys($paidByUser),
            ...array_keys($owedByUser),
            ...array_keys($settlementsPaidByUser),
            ...array_keys($settlementsReceivedByUser),
        ]));
        sort($allUserIds);

        $users = User::whereIn('id', $allUserIds)->get()->keyBy('id');

        $netBalancesByUserId = [];
        $balances = [];

        foreach ($allUserIds as $userId) {
            $paid = $paidByUser[$userId] ?? 0;
            $owed = $owedByUser[$userId] ?? 0;
            $settledPaid = $settlementsPaidByUser[$userId] ?? 0;
            $settledReceived = $settlementsReceivedByUser[$userId] ?? 0;
            $net = ($paid - $owed) + ($settledPaid - $settledReceived);

            $netBalancesByUserId[$userId] = $net;

            $balances[] = [
                'user_id' => $userId,
                'user' => $users->get($userId),
                'paid_cents' => $paid,
                'owed_cents' => $owed,
                'settlements_paid_cents' => $settledPaid,
                'settlements_received_cents' => $settledReceived,
                'net_balance_cents' => $net,
            ];
        }

        $rawSuggestions = $this->debtSimplifier->simplify($netBalancesByUserId);

        $suggestedSettlements = array_map(
            static fn (array $suggestion): array => [
                'from_user_id' => $suggestion['from_user_id'],
                'from_user' => $users->get($suggestion['from_user_id']),
                'to_user_id' => $suggestion['to_user_id'],
                'to_user' => $users->get($suggestion['to_user_id']),
                'amount_cents' => $suggestion['amount_cents'],
            ],
            $rawSuggestions,
        );

        return [
            'currency_code' => $household->currency_code,
            'balances' => $balances,
            'suggested_settlements' => $suggestedSettlements,
        ];
    }

    /**
     * @param  array<int|string, mixed>  $raw
     * @return array<int, int>
     */
    private function pluckIntMap(array $raw): array
    {
        $map = [];
        foreach ($raw as $key => $value) {
            $map[(int) $key] = (int) $value;
        }

        return $map;
    }
}
