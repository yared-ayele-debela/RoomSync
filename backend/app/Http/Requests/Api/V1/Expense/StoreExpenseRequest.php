<?php

namespace App\Http\Requests\Api\V1\Expense;

use App\Enums\SplitType;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreExpenseRequest extends FormRequest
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
            'paid_by_user_id' => ['required', 'integer'],
            'title' => ['required', 'string', 'min:1', 'max:140'],
            'description' => ['sometimes', 'nullable', 'string', 'max:1000'],
            'category' => ['sometimes', 'nullable', 'string', 'max:40'],
            'amount_cents' => ['required', 'integer', 'min:1', 'max:999999999999'],
            'split_type' => ['required', 'string', Rule::enum(SplitType::class)],
            'expense_date' => ['required', 'date_format:Y-m-d'],
            'splits' => ['required', 'array', 'min:1', 'max:100'],
            'splits.*.user_id' => ['required', 'integer'],
            'splits.*.amount_cents' => ['sometimes', 'nullable', 'integer', 'min:0'],
            'splits.*.percentage_bps' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:10000'],
        ];
    }
}
