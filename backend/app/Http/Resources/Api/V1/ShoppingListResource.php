<?php

namespace App\Http\Resources\Api\V1;

use App\Models\ShoppingList;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin ShoppingList
 */
class ShoppingListResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->uuid,
            'name' => $this->name,
            'is_archived' => $this->is_archived,
            'created_by_user_id' => $this->created_by_user_id,
            'items_count' => $this->whenCounted('items'),
            'unchecked_items_count' => $this->whenCounted('unchecked_items'),
            'items' => ShoppingItemResource::collection($this->whenLoaded('items')),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
