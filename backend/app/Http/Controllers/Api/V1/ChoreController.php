<?php

namespace App\Http\Controllers\Api\V1;

use App\Enums\ChoreStatus;
use App\Enums\RecurrenceRule;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Chore\StoreChoreRequest;
use App\Http\Requests\Api\V1\Chore\UpdateChoreRequest;
use App\Http\Resources\Api\V1\ChoreResource;
use App\Models\Chore;
use App\Models\Household;
use App\Models\User;
use App\Services\ChoreService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;

class ChoreController extends Controller
{
    public function __construct(private readonly ChoreService $choreService) {}

    public function index(Request $request, Household $household): AnonymousResourceCollection
    {
        Gate::authorize('viewAny', [Chore::class, $household]);

        /** @var User $user */
        $user = $request->user();
        $perPage = min(max((int) $request->integer('per_page', 30), 1), 100);

        $query = $household->chores()
            ->with(['creator', 'assignee', 'completedBy']);

        $status = $request->query('status');
        if (is_string($status) && in_array($status, [ChoreStatus::Pending->value, ChoreStatus::Completed->value], true)) {
            $query->where('status', $status);
        }

        $assignedTo = $request->query('assigned_to');
        if ($assignedTo === 'me') {
            $query->where('assigned_to_user_id', $user->id);
        } elseif ($assignedTo === 'unassigned') {
            $query->whereNull('assigned_to_user_id');
        } elseif ($request->filled('assigned_to_user_id')) {
            $query->where('assigned_to_user_id', $request->integer('assigned_to_user_id'));
        }

        if ($request->boolean('overdue')) {
            $query->where('status', ChoreStatus::Pending->value)
                ->whereNotNull('due_date')
                ->whereDate('due_date', '<', now()->toDateString());
        }

        $chores = $query
            ->orderByRaw("CASE WHEN status = 'pending' THEN 0 ELSE 1 END")
            ->orderByRaw('CASE WHEN due_date IS NULL THEN 1 ELSE 0 END')
            ->orderBy('due_date')
            ->orderByDesc('id')
            ->paginate($perPage);

        return ChoreResource::collection($chores);
    }

    public function store(StoreChoreRequest $request, Household $household): JsonResponse
    {
        Gate::authorize('create', [Chore::class, $household]);

        /** @var User $user */
        $user = $request->user();

        /** @var array{
         *     title: string,
         *     description?: string|null,
         *     assigned_to_user_id?: int|null,
         *     due_date?: string|null,
         *     recurrence_rule?: string,
         *     recurrence_interval?: int,
         * } $validated
         */
        $validated = $request->validated();

        $chore = $this->choreService->createChore(
            household: $household,
            actor: $user,
            payload: [
                'title' => $validated['title'],
                'description' => $validated['description'] ?? null,
                'assigned_to_user_id' => isset($validated['assigned_to_user_id'])
                    ? (int) $validated['assigned_to_user_id']
                    : null,
                'due_date' => $validated['due_date'] ?? null,
                'recurrence_rule' => isset($validated['recurrence_rule'])
                    ? RecurrenceRule::from($validated['recurrence_rule'])
                    : RecurrenceRule::None,
                'recurrence_interval' => isset($validated['recurrence_interval'])
                    ? (int) $validated['recurrence_interval']
                    : 1,
            ],
        );

        return (new ChoreResource($chore))
            ->response()
            ->setStatusCode(201);
    }

    public function show(Household $household, Chore $chore): ChoreResource
    {
        Gate::authorize('view', [$chore, $household]);

        $chore->load(['creator', 'assignee', 'completedBy']);

        return new ChoreResource($chore);
    }

    public function update(
        UpdateChoreRequest $request,
        Household $household,
        Chore $chore,
    ): ChoreResource {
        Gate::authorize('update', [$chore, $household]);

        /** @var User $user */
        $user = $request->user();

        /** @var array{
         *     title?: string,
         *     description?: string|null,
         *     assigned_to_user_id?: int|null,
         *     due_date?: string|null,
         *     recurrence_rule?: string,
         *     recurrence_interval?: int,
         * } $validated
         */
        $validated = $request->validated();

        /** @var array{
         *     title?: string,
         *     description?: string|null,
         *     assigned_to_user_id?: int|null,
         *     due_date?: string|null,
         *     recurrence_rule?: RecurrenceRule,
         *     recurrence_interval?: int,
         * } $payload
         */
        $payload = [];

        if (array_key_exists('title', $validated)) {
            $payload['title'] = $validated['title'];
        }
        if (array_key_exists('description', $validated)) {
            $payload['description'] = $validated['description'];
        }
        if (array_key_exists('assigned_to_user_id', $validated)) {
            $payload['assigned_to_user_id'] = $validated['assigned_to_user_id'] !== null
                ? (int) $validated['assigned_to_user_id']
                : null;
        }
        if (array_key_exists('due_date', $validated)) {
            $payload['due_date'] = $validated['due_date'];
        }
        if (array_key_exists('recurrence_rule', $validated)) {
            $payload['recurrence_rule'] = RecurrenceRule::from($validated['recurrence_rule']);
        }
        if (array_key_exists('recurrence_interval', $validated)) {
            $payload['recurrence_interval'] = (int) $validated['recurrence_interval'];
        }

        $updated = $this->choreService->updateChore(
            household: $household,
            actor: $user,
            chore: $chore,
            payload: $payload,
        );

        return new ChoreResource($updated);
    }

    public function complete(Request $request, Household $household, Chore $chore): JsonResponse
    {
        Gate::authorize('complete', [$chore, $household]);

        /** @var User $user */
        $user = $request->user();

        $result = $this->choreService->completeChore($household, $user, $chore);

        return response()->json([
            'data' => [
                'chore' => new ChoreResource($result['chore']),
                'next_chore' => $result['next_chore'] !== null
                    ? new ChoreResource($result['next_chore'])
                    : null,
            ],
        ]);
    }

    public function reopen(Request $request, Household $household, Chore $chore): ChoreResource
    {
        Gate::authorize('reopen', [$chore, $household]);

        /** @var User $user */
        $user = $request->user();

        $reopened = $this->choreService->reopenChore($household, $user, $chore);

        return new ChoreResource($reopened);
    }

    public function destroy(Request $request, Household $household, Chore $chore): Response
    {
        Gate::authorize('delete', [$chore, $household]);

        /** @var User $user */
        $user = $request->user();

        $this->choreService->deleteChore($household, $user, $chore);

        return response()->noContent();
    }
}
