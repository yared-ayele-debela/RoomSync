<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\Api\V1\UserResource;
use App\Models\Household;
use App\Services\BalanceService;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Gate;

class BalanceController extends Controller
{
    public function __construct(private readonly BalanceService $balanceService) {}

    public function __invoke(Household $household): JsonResponse
    {
        Gate::authorize('view', $household);

        $summary = $this->balanceService->calculateForHousehold($household);

        $balances = array_map(
            static fn (array $row): array => [
                'user_id' => $row['user_id'],
                'user' => $row['user'] !== null ? new UserResource($row['user']) : null,
                'paid_cents' => $row['paid_cents'],
                'owed_cents' => $row['owed_cents'],
                'settlements_paid_cents' => $row['settlements_paid_cents'],
                'settlements_received_cents' => $row['settlements_received_cents'],
                'net_balance_cents' => $row['net_balance_cents'],
            ],
            $summary['balances'],
        );

        $suggestedSettlements = array_map(
            static fn (array $suggestion): array => [
                'from_user_id' => $suggestion['from_user_id'],
                'from_user' => $suggestion['from_user'] !== null ? new UserResource($suggestion['from_user']) : null,
                'to_user_id' => $suggestion['to_user_id'],
                'to_user' => $suggestion['to_user'] !== null ? new UserResource($suggestion['to_user']) : null,
                'amount_cents' => $suggestion['amount_cents'],
            ],
            $summary['suggested_settlements'],
        );

        return response()->json([
            'data' => [
                'currency_code' => $summary['currency_code'],
                'balances' => $balances,
                'suggested_settlements' => $suggestedSettlements,
            ],
        ]);
    }
}
