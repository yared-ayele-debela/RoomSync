<?php

namespace App\Http\Resources\Api\V1;

use App\Models\HouseholdInvitation;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin HouseholdInvitation
 */
class HouseholdInvitationResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        $status = match (true) {
            $this->isAccepted() => 'accepted',
            $this->isRevoked() => 'revoked',
            $this->isExpired() => 'expired',
            default => 'pending',
        };

        return [
            'id' => $this->uuid,
            'email' => $this->email,
            'role' => $this->role->value,
            'status' => $status,
            'expires_at' => $this->expires_at->toIso8601String(),
            'accepted_at' => $this->accepted_at?->toIso8601String(),
            'revoked_at' => $this->revoked_at?->toIso8601String(),
            'invited_by' => new UserResource($this->whenLoaded('inviter')),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
