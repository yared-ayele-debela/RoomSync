<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Settlement\StoreSettlementRequest;
use App\Http\Resources\Api\V1\SettlementResource;
use App\Models\Household;
use App\Models\Settlement;
use App\Models\User;
use App\Services\SettlementService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;
use Illuminate\Validation\ValidationException;

class SettlementController extends Controller
{
    public function __construct(private readonly SettlementService $settlementService) {}

    public function index(Request $request, Household $household): AnonymousResourceCollection
    {
        Gate::authorize('viewAny', [Settlement::class, $household]);

        $perPage = min(max((int) $request->integer('per_page', 20), 1), 100);

        $settlements = $household->settlements()
            ->with(['payer', 'payee', 'recordedBy'])
            ->orderByDesc('settled_at')
            ->orderByDesc('id')
            ->paginate($perPage);

        return SettlementResource::collection($settlements);
    }

    public function store(StoreSettlementRequest $request, Household $household): JsonResponse
    {
        $idempotencyKey = $request->header('Idempotency-Key');
        if (is_string($idempotencyKey) && mb_strlen(trim($idempotencyKey)) > 64) {
            throw ValidationException::withMessages([
                'idempotency_key' => ['Idempotency-Key header may not exceed 64 characters.'],
            ]);
        }

        /** @var array{
         *     uuid?: string|null,
         *     payer_user_id: int,
         *     payee_user_id: int,
         *     amount_cents: int,
         *     note?: string|null,
         *     settled_at?: string|null,
         * } $validated
         */
        $validated = $request->validated();

        $payerUserId = (int) $validated['payer_user_id'];
        $payeeUserId = (int) $validated['payee_user_id'];

        Gate::authorize('create', [Settlement::class, $household, $payerUserId, $payeeUserId]);

        /** @var User $user */
        $user = $request->user();

        $result = $this->settlementService->recordSettlement(
            household: $household,
            actor: $user,
            payload: [
                'uuid' => $validated['uuid'] ?? null,
                'payer_user_id' => $payerUserId,
                'payee_user_id' => $payeeUserId,
                'amount_cents' => (int) $validated['amount_cents'],
                'note' => $validated['note'] ?? null,
                'settled_at' => $validated['settled_at'] ?? null,
            ],
            idempotencyKey: is_string($idempotencyKey) ? $idempotencyKey : null,
        );

        $response = (new SettlementResource($result['settlement']))
            ->response()
            ->setStatusCode($result['replayed'] ? 200 : 201);

        if ($result['replayed']) {
            $response->header('X-Idempotent-Replay', 'true');
        }

        return $response;
    }

    public function destroy(Household $household, Settlement $settlement): Response
    {
        Gate::authorize('delete', [$settlement, $household]);

        $this->settlementService->deleteSettlement($settlement);

        return response()->noContent();
    }
}
