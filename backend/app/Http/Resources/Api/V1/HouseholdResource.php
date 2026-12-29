<?php

namespace App\Http\Resources\Api\V1;

use App\Models\Household;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Household
 */
class HouseholdResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        $user = $request->user();
        $myRole = null;

        if ($user instanceof User) {
            if ($this->relationLoaded('members')) {
                $membership = $this->members->firstWhere('user_id', $user->id);
                $myRole = $membership?->role->value;
            } elseif (isset($this->pivot) && isset($this->pivot->role)) {
                $myRole = (string) $this->pivot->role;
            }
        }

        return [
            'id' => $this->uuid,
            'name' => $this->name,
            'currency_code' => $this->currency_code,
            'my_role' => $myRole,
            'members_count' => $this->whenCounted('members'),
            'members' => HouseholdMemberResource::collection($this->whenLoaded('members')),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
