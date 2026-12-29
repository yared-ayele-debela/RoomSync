<?php

namespace App\Http\Resources\Api\V1;

use App\Enums\BillStatus;
use App\Models\Bill;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Bill
 */
class BillResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        $today = now()->startOfDay();
        $dueStart = $this->due_date->copy()->startOfDay();

        $isPending = $this->status === BillStatus::Pending;
        $isOverdue = $isPending && $dueStart->lt($today);
        $isDueSoon = $isPending
            && ! $isOverdue
            && $dueStart->lte($today->copy()->addDays($this->remind_days_before));

        $displayStatus = match (true) {
            ! $isPending => 'paid',
            $isOverdue => 'overdue',
            $isDueSoon => 'due_soon',
            default => 'upcoming',
        };

        return [
            'id' => $this->uuid,
            'title' => $this->title,
            'vendor' => $this->vendor,
            'notes' => $this->notes,
            'amount_cents' => $this->amount_cents,
            'currency_code' => $this->currency_code,
            'due_date' => $this->due_date->toDateString(),
            'status' => $this->status->value,
            'display_status' => $displayStatus,
            'is_overdue' => $isOverdue,
            'is_due_soon' => $isDueSoon,
            'recurrence_rule' => $this->recurrence_rule->value,
            'recurrence_interval' => $this->recurrence_interval,
            'remind_days_before' => $this->remind_days_before,
            'assigned_to_user_id' => $this->assigned_to_user_id,
            'created_by_user_id' => $this->created_by_user_id,
            'paid_by_user_id' => $this->paid_by_user_id,
            'paid_at' => $this->paid_at?->toIso8601String(),
            'assignee' => new UserResource($this->whenLoaded('assignee')),
            'creator' => new UserResource($this->whenLoaded('creator')),
            'paid_by' => new UserResource($this->whenLoaded('paidBy')),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
