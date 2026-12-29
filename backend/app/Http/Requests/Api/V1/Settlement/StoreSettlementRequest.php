<?php

namespace App\Http\Requests\Api\V1\Settlement;

use Illuminate\Foundation\Http\FormRequest;

class StoreSettlementRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'uuid' => ['sometimes', 'nullable', 'uuid'],
            'payer_user_id' => ['required', 'integer'],
            'payee_user_id' => ['required', 'integer', 'different:payer_user_id'],
            'amount_cents' => ['required', 'integer', 'min:1', 'max:999999999999'],
            'note' => ['sometimes', 'nullable', 'string', 'max:255'],
            'settled_at' => ['sometimes', 'nullable', 'date'],
        ];
    }
}
