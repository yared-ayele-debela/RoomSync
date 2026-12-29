<?php

namespace App\Http\Resources\Api\V1;

use App\Models\Settlement;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Settlement
 */
class SettlementResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->uuid,
            'payer_user_id' => $this->payer_user_id,
            'payee_user_id' => $this->payee_user_id,
            'recorded_by_user_id' => $this->recorded_by_user_id,
            'amount_cents' => $this->amount_cents,
            'currency_code' => $this->currency_code,
            'status' => $this->status->value,
            'note' => $this->note,
            'settled_at' => $this->settled_at->toIso8601String(),
            'payer' => new UserResource($this->whenLoaded('payer')),
            'payee' => new UserResource($this->whenLoaded('payee')),
            'recorded_by' => new UserResource($this->whenLoaded('recordedBy')),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
