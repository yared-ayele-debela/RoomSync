<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Household\StoreHouseholdRequest;
use App\Http\Requests\Api\V1\Household\UpdateHouseholdRequest;
use App\Http\Resources\Api\V1\HouseholdResource;
use App\Models\Household;
use App\Models\User;
use App\Services\HouseholdService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\Gate;

class HouseholdController extends Controller
{
    public function __construct(private readonly HouseholdService $householdService) {}

    public function index(Request $request): AnonymousResourceCollection
    {
        /** @var User $user */
        $user = $request->user();

        $households = $user->households()
            ->withCount('members')
            ->orderBy('households.created_at')
            ->get();

        return HouseholdResource::collection($households);
    }

    public function store(StoreHouseholdRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        /** @var array{name: string, currency_code?: string} $validated */
        $validated = $request->validated();

        $household = $this->householdService->createHousehold(
            creator: $user,
            name: $validated['name'],
            currencyCode: $validated['currency_code'] ?? 'USD',
        );

        return (new HouseholdResource($household))
            ->response()
            ->setStatusCode(201);
    }

    public function show(Household $household): HouseholdResource
    {
        Gate::authorize('view', $household);

        $household->load(['members.user'])->loadCount('members');

        return new HouseholdResource($household);
    }

    public function update(UpdateHouseholdRequest $request, Household $household): HouseholdResource
    {
        Gate::authorize('update', $household);

        /** @var array{name?: string, currency_code?: string} $validated */
        $validated = $request->validated();

        $updated = $this->householdService->updateHousehold(
            household: $household,
            name: $validated['name'] ?? null,
            currencyCode: $validated['currency_code'] ?? null,
        );

        $updated->loadCount('members');

        return new HouseholdResource($updated);
    }
}
