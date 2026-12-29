<?php

namespace App\Http\Resources\Api\V1;

use App\Models\ExpenseSplit;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin ExpenseSplit
 */
class ExpenseSplitResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'user_id' => $this->user_id,
            'amount_cents' => $this->amount_cents,
            'percentage_bps' => $this->percentage_bps,
            'user' => new UserResource($this->whenLoaded('user')),
        ];
    }
}
