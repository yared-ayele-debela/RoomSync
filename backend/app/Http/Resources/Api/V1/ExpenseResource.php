<?php

namespace App\Http\Resources\Api\V1;

use App\Models\Expense;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Expense
 */
class ExpenseResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->uuid,
            'paid_by_user_id' => $this->paid_by_user_id,
            'created_by_user_id' => $this->created_by_user_id,
            'title' => $this->title,
            'description' => $this->description,
            'category' => $this->category,
            'amount_cents' => $this->amount_cents,
            'currency_code' => $this->currency_code,
            'split_type' => $this->split_type->value,
            'expense_date' => $this->expense_date->toDateString(),
            'paid_by' => new UserResource($this->whenLoaded('paidBy')),
            'created_by' => new UserResource($this->whenLoaded('createdBy')),
            'splits' => ExpenseSplitResource::collection($this->whenLoaded('splits')),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
