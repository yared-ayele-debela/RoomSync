<?php

namespace App\Http\Controllers\Api\V1;

use App\Enums\BillRecurrenceRule;
use App\Enums\BillStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Bill\StoreBillRequest;
use App\Http\Requests\Api\V1\Bill\UpdateBillRequest;
use App\Http\Resources\Api\V1\BillResource;
use App\Models\Bill;
use App\Models\Household;
use App\Models\User;
use App\Services\BillService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;

class BillController extends Controller
{
    public function __construct(private readonly BillService $billService) {}

    public function index(Request $request, Household $household): AnonymousResourceCollection
    {
        Gate::authorize('viewAny', [Bill::class, $household]);

        $perPage = min(max((int) $request->integer('per_page', 30), 1), 100);
        $query = $household->bills()->with(['creator', 'assignee', 'paidBy']);

        $status = $request->query('status');
        if (is_string($status) && in_array($status, [BillStatus::Pending->value, BillStatus::Paid->value], true)) {
            $query->where('status', $status);
        }

        if ($request->boolean('overdue')) {
            $query->where('status', BillStatus::Pending->value)
                ->whereDate('due_date', '<', now()->toDateString());
        }

        if ($request->boolean('due_soon')) {
            $today = now()->toDateString();
            $query->where('status', BillStatus::Pending->value)
                ->whereDate('due_date', '>=', $today)
                ->whereRaw('DATE_SUB(due_date, INTERVAL remind_days_before DAY) <= ?', [$today]);
        }

        $bills = $query
            ->orderByRaw("CASE WHEN status = 'pending' THEN 0 ELSE 1 END")
            ->orderBy('due_date')
            ->orderByDesc('id')
            ->paginate($perPage);

        return BillResource::collection($bills);
    }

    public function store(StoreBillRequest $request, Household $household): JsonResponse
    {
        Gate::authorize('create', [Bill::class, $household]);

        /** @var User $user */
        $user = $request->user();

        /** @var array{
         *     title: string,
         *     vendor?: string|null,
         *     notes?: string|null,
         *     amount_cents: int,
         *     due_date: string,
         *     assigned_to_user_id?: int|null,
         *     recurrence_rule?: string,
         *     recurrence_interval?: int,
         *     remind_days_before?: int,
         * } $validated
         */
        $validated = $request->validated();

        $bill = $this->billService->createBill(
            household: $household,
            actor: $user,
            payload: [
                'title' => $validated['title'],
                'vendor' => $validated['vendor'] ?? null,
                'notes' => $validated['notes'] ?? null,
                'amount_cents' => (int) $validated['amount_cents'],
                'due_date' => $validated['due_date'],
                'assigned_to_user_id' => isset($validated['assigned_to_user_id'])
                    ? (int) $validated['assigned_to_user_id']
                    : null,
                'recurrence_rule' => isset($validated['recurrence_rule'])
                    ? BillRecurrenceRule::from($validated['recurrence_rule'])
                    : BillRecurrenceRule::None,
                'recurrence_interval' => isset($validated['recurrence_interval'])
                    ? (int) $validated['recurrence_interval']
                    : 1,
                'remind_days_before' => isset($validated['remind_days_before'])
                    ? (int) $validated['remind_days_before']
                    : 3,
            ],
        );

        return (new BillResource($bill))
            ->response()
            ->setStatusCode(201);
    }

    public function show(Household $household, Bill $bill): BillResource
    {
        Gate::authorize('view', [$bill, $household]);

        $bill->load(['creator', 'assignee', 'paidBy']);

        return new BillResource($bill);
    }

    public function update(
        UpdateBillRequest $request,
        Household $household,
        Bill $bill,
    ): BillResource {
        Gate::authorize('update', [$bill, $household]);

        /** @var User $user */
        $user = $request->user();

        /** @var array{
         *     title?: string,
         *     vendor?: string|null,
         *     notes?: string|null,
         *     amount_cents?: int,
         *     due_date?: string,
         *     assigned_to_user_id?: int|null,
         *     recurrence_rule?: string,
         *     recurrence_interval?: int,
         *     remind_days_before?: int,
         * } $validated
         */
        $validated = $request->validated();

        /** @var array{
         *     title?: string,
         *     vendor?: string|null,
         *     notes?: string|null,
         *     amount_cents?: int,
         *     due_date?: string,
         *     assigned_to_user_id?: int|null,
         *     recurrence_rule?: BillRecurrenceRule,
         *     recurrence_interval?: int,
         *     remind_days_before?: int,
         * } $payload
         */
        $payload = [];

        if (array_key_exists('title', $validated)) {
            $payload['title'] = $validated['title'];
        }
        if (array_key_exists('vendor', $validated)) {
            $payload['vendor'] = $validated['vendor'];
        }
        if (array_key_exists('notes', $validated)) {
            $payload['notes'] = $validated['notes'];
        }
        if (array_key_exists('amount_cents', $validated)) {
            $payload['amount_cents'] = (int) $validated['amount_cents'];
        }
        if (array_key_exists('due_date', $validated)) {
            $payload['due_date'] = $validated['due_date'];
        }
        if (array_key_exists('assigned_to_user_id', $validated)) {
            $payload['assigned_to_user_id'] = $validated['assigned_to_user_id'] !== null
                ? (int) $validated['assigned_to_user_id']
                : null;
        }
        if (array_key_exists('recurrence_rule', $validated)) {
            $payload['recurrence_rule'] = BillRecurrenceRule::from($validated['recurrence_rule']);
        }
        if (array_key_exists('recurrence_interval', $validated)) {
            $payload['recurrence_interval'] = (int) $validated['recurrence_interval'];
        }
        if (array_key_exists('remind_days_before', $validated)) {
            $payload['remind_days_before'] = (int) $validated['remind_days_before'];
        }

        $updated = $this->billService->updateBill($household, $user, $bill, $payload);

        return new BillResource($updated);
    }

    public function pay(Request $request, Household $household, Bill $bill): JsonResponse
    {
        Gate::authorize('pay', [$bill, $household]);

        /** @var User $user */
        $user = $request->user();

        $result = $this->billService->markPaid($household, $user, $bill);

        return response()->json([
            'data' => [
                'bill' => new BillResource($result['bill']),
                'next_bill' => $result['next_bill'] !== null
                    ? new BillResource($result['next_bill'])
                    : null,
            ],
        ]);
    }

    public function reopen(Request $request, Household $household, Bill $bill): BillResource
    {
        Gate::authorize('reopen', [$bill, $household]);

        /** @var User $user */
        $user = $request->user();

        $reopened = $this->billService->reopenBill($household, $user, $bill);

        return new BillResource($reopened);
    }

    public function destroy(Request $request, Household $household, Bill $bill): Response
    {
        Gate::authorize('delete', [$bill, $household]);

        /** @var User $user */
        $user = $request->user();

        $this->billService->deleteBill($household, $user, $bill);

        return response()->noContent();
    }
}
