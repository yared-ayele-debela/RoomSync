<?php

namespace App\Http\Resources\Api\V1;

use App\Models\ShoppingItem;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin ShoppingItem
 */
class ShoppingItemResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->uuid,
            'name' => $this->name,
            'quantity' => $this->quantity,
            'notes' => $this->notes,
            'is_checked' => $this->is_checked,
            'checked_at' => $this->checked_at?->toIso8601String(),
            'added_by' => new UserResource($this->whenLoaded('addedBy')),
            'checked_by' => new UserResource($this->whenLoaded('checkedBy')),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
