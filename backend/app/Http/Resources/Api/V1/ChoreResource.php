<?php

namespace App\Http\Resources\Api\V1;

use App\Enums\ChoreStatus;
use App\Models\Chore;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Chore
 */
class ChoreResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        $isOverdue = $this->status === ChoreStatus::Pending
            && $this->due_date !== null
            && $this->due_date->copy()->startOfDay()->lt(now()->startOfDay());

        return [
            'id' => $this->uuid,
            'title' => $this->title,
            'description' => $this->description,
            'status' => $this->status->value,
            'due_date' => $this->due_date?->toDateString(),
            'is_overdue' => $isOverdue,
            'recurrence_rule' => $this->recurrence_rule->value,
            'recurrence_interval' => $this->recurrence_interval,
            'assigned_to_user_id' => $this->assigned_to_user_id,
            'created_by_user_id' => $this->created_by_user_id,
            'completed_by_user_id' => $this->completed_by_user_id,
            'completed_at' => $this->completed_at?->toIso8601String(),
            'assignee' => new UserResource($this->whenLoaded('assignee')),
            'creator' => new UserResource($this->whenLoaded('creator')),
            'completed_by' => new UserResource($this->whenLoaded('completedBy')),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
