<?php

namespace App\Http\Controllers\Api\V1;

use App\Enums\HouseholdRole;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Household\AcceptInvitationRequest;
use App\Http\Requests\Api\V1\Household\StoreInvitationRequest;
use App\Http\Resources\Api\V1\HouseholdInvitationResource;
use App\Http\Resources\Api\V1\HouseholdMemberResource;
use App\Models\Household;
use App\Models\HouseholdInvitation;
use App\Models\User;
use App\Services\InvitationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;

class HouseholdInvitationController extends Controller
{
    public function __construct(private readonly InvitationService $invitationService) {}

    public function index(Household $household): AnonymousResourceCollection
    {
        Gate::authorize('manageInvitations', $household);

        $invitations = $household->invitations()
            ->pending()
            ->with('inviter')
            ->latest()
            ->get();

        return HouseholdInvitationResource::collection($invitations);
    }

    public function store(StoreInvitationRequest $request, Household $household): JsonResponse
    {
        Gate::authorize('manageInvitations', $household);

        /** @var User $user */
        $user = $request->user();

        /** @var array{email: string, role?: string, expires_in_days?: int} $validated */
        $validated = $request->validated();

        $result = $this->invitationService->createInvitation(
            household: $household,
            inviter: $user,
            email: $validated['email'],
            role: isset($validated['role']) ? HouseholdRole::from($validated['role']) : HouseholdRole::Member,
            expiresInDays: $validated['expires_in_days'] ?? InvitationService::DEFAULT_EXPIRY_DAYS,
        );

        return response()->json([
            'data' => [
                'invitation' => new HouseholdInvitationResource($result['invitation']),
                'token' => $result['plain_token'],
            ],
        ], 201);
    }

    public function destroy(Household $household, HouseholdInvitation $invitation): Response
    {
        Gate::authorize('manageInvitations', $household);

        $this->invitationService->revokeInvitation($invitation);

        return response()->noContent();
    }

    public function accept(AcceptInvitationRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        /** @var array{token: string} $validated */
        $validated = $request->validated();

        $member = $this->invitationService->acceptInvitation(
            user: $user,
            plainToken: $validated['token'],
        );

        return (new HouseholdMemberResource($member))
            ->response()
            ->setStatusCode(201);
    }
}
