<?php

namespace App\Http\Controllers\Api\V1;

use App\Enums\SplitType;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Expense\StoreExpenseRequest;
use App\Http\Requests\Api\V1\Expense\UpdateExpenseRequest;
use App\Http\Resources\Api\V1\ExpenseResource;
use App\Models\Expense;
use App\Models\Household;
use App\Models\User;
use App\Services\ExpenseService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;
use Illuminate\Validation\ValidationException;

class ExpenseController extends Controller
{
    public function __construct(private readonly ExpenseService $expenseService) {}

    public function index(Request $request, Household $household): AnonymousResourceCollection
    {
        Gate::authorize('viewAny', [Expense::class, $household]);

        $perPage = min(max((int) $request->integer('per_page', 20), 1), 100);

        $query = $household->expenses()
            ->with(['paidBy', 'createdBy', 'splits.user'])
            ->orderByDesc('expense_date')
            ->orderByDesc('id');

        $category = $request->query('category');
        if (is_string($category) && trim($category) !== '') {
            $query->where('category', mb_strtolower(trim($category)));
        }

        if ($request->filled('paid_by_user_id')) {
            $query->where('paid_by_user_id', $request->integer('paid_by_user_id'));
        }

        return ExpenseResource::collection($query->paginate($perPage));
    }

    public function store(StoreExpenseRequest $request, Household $household): JsonResponse
    {
        Gate::authorize('create', [Expense::class, $household]);

        $idempotencyKey = $request->header('Idempotency-Key');
        if (is_string($idempotencyKey) && mb_strlen(trim($idempotencyKey)) > 64) {
            throw ValidationException::withMessages([
                'idempotency_key' => ['Idempotency-Key header may not exceed 64 characters.'],
            ]);
        }

        /** @var User $user */
        $user = $request->user();

        /** @var array{
         *     uuid?: string|null,
         *     paid_by_user_id: int,
         *     title: string,
         *     description?: string|null,
         *     category?: string|null,
         *     amount_cents: int,
         *     split_type: string,
         *     expense_date: string,
         *     splits: list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>,
         * } $validated
         */
        $validated = $request->validated();

        $result = $this->expenseService->createExpense(
            household: $household,
            actor: $user,
            payload: [
                'uuid' => $validated['uuid'] ?? null,
                'paid_by_user_id' => (int) $validated['paid_by_user_id'],
                'title' => $validated['title'],
                'description' => $validated['description'] ?? null,
                'category' => $validated['category'] ?? null,
                'amount_cents' => (int) $validated['amount_cents'],
                'split_type' => SplitType::from($validated['split_type']),
                'expense_date' => $validated['expense_date'],
                'splits' => $this->normalizeSplits($validated['splits']),
            ],
            idempotencyKey: is_string($idempotencyKey) ? $idempotencyKey : null,
        );

        $response = (new ExpenseResource($result['expense']))
            ->response()
            ->setStatusCode($result['replayed'] ? 200 : 201);

        if ($result['replayed']) {
            $response->header('X-Idempotent-Replay', 'true');
        }

        return $response;
    }

    public function show(Household $household, Expense $expense): ExpenseResource
    {
        Gate::authorize('view', [$expense, $household]);

        $expense->load(['paidBy', 'createdBy', 'splits.user']);

        return new ExpenseResource($expense);
    }

    public function update(
        UpdateExpenseRequest $request,
        Household $household,
        Expense $expense,
    ): ExpenseResource {
        Gate::authorize('update', [$expense, $household]);

        /** @var array{
         *     paid_by_user_id?: int,
         *     title?: string,
         *     description?: string|null,
         *     category?: string|null,
         *     amount_cents?: int,
         *     split_type?: string,
         *     expense_date?: string,
         *     splits?: list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>,
         * } $validated
         */
        $validated = $request->validated();

        /** @var array{
         *     paid_by_user_id?: int,
         *     title?: string,
         *     description?: string|null,
         *     category?: string|null,
         *     amount_cents?: int,
         *     split_type?: SplitType,
         *     expense_date?: string,
         *     splits?: list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>,
         * } $payload
         */
        $payload = [];

        if (array_key_exists('paid_by_user_id', $validated)) {
            $payload['paid_by_user_id'] = (int) $validated['paid_by_user_id'];
        }
        if (array_key_exists('title', $validated)) {
            $payload['title'] = $validated['title'];
        }
        if (array_key_exists('description', $validated)) {
            $payload['description'] = $validated['description'];
        }
        if (array_key_exists('category', $validated)) {
            $payload['category'] = $validated['category'];
        }
        if (array_key_exists('amount_cents', $validated)) {
            $payload['amount_cents'] = (int) $validated['amount_cents'];
        }
        if (array_key_exists('split_type', $validated)) {
            $payload['split_type'] = SplitType::from($validated['split_type']);
        }
        if (array_key_exists('expense_date', $validated)) {
            $payload['expense_date'] = $validated['expense_date'];
        }
        if (array_key_exists('splits', $validated)) {
            $payload['splits'] = $this->normalizeSplits($validated['splits']);
        }

        $updated = $this->expenseService->updateExpense(
            household: $household,
            expense: $expense,
            payload: $payload,
        );

        return new ExpenseResource($updated);
    }

    public function destroy(Household $household, Expense $expense): Response
    {
        Gate::authorize('delete', [$expense, $household]);

        $this->expenseService->deleteExpense($expense);

        return response()->noContent();
    }

    /**
     * @param  list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>  $splits
     * @return list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>
     */
    private function normalizeSplits(array $splits): array
    {
        return array_map(
            static fn (array $split): array => [
                'user_id' => (int) $split['user_id'],
                'amount_cents' => isset($split['amount_cents']) ? (int) $split['amount_cents'] : null,
                'percentage_bps' => isset($split['percentage_bps']) ? (int) $split['percentage_bps'] : null,
            ],
            $splits,
        );
    }
}
