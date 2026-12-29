<?php

namespace App\Http\Controllers\Api\V1;

use App\Enums\HouseholdRole;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Household\UpdateMemberRoleRequest;
use App\Http\Resources\Api\V1\HouseholdMemberResource;
use App\Models\Household;
use App\Models\HouseholdMember;
use App\Services\HouseholdService;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;

class HouseholdMemberController extends Controller
{
    public function __construct(private readonly HouseholdService $householdService) {}

    public function index(Household $household): AnonymousResourceCollection
    {
        Gate::authorize('view', $household);

        $members = $household->members()
            ->with('user')
            ->orderBy('joined_at')
            ->get();

        return HouseholdMemberResource::collection($members);
    }

    public function update(
        UpdateMemberRoleRequest $request,
        Household $household,
        HouseholdMember $member,
    ): HouseholdMemberResource {
        Gate::authorize('manageMembers', $household);

        /** @var array{role: string} $validated */
        $validated = $request->validated();

        $updated = $this->householdService->updateMemberRole(
            household: $household,
            member: $member,
            newRole: HouseholdRole::from($validated['role']),
        );

        return new HouseholdMemberResource($updated);
    }

    public function destroy(Household $household, HouseholdMember $member): Response
    {
        Gate::authorize('removeMember', [$household, $member]);

        $this->householdService->removeMember($household, $member);

        return response()->noContent();
    }
}
