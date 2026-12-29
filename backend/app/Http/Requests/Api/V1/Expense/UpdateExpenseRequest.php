<?php

namespace App\Http\Requests\Api\V1\Expense;

use App\Enums\SplitType;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdateExpenseRequest extends FormRequest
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
            'paid_by_user_id' => ['sometimes', 'required', 'integer'],
            'title' => ['sometimes', 'required', 'string', 'min:1', 'max:140'],
            'description' => ['sometimes', 'nullable', 'string', 'max:1000'],
            'category' => ['sometimes', 'nullable', 'string', 'max:40'],
            'amount_cents' => ['sometimes', 'required', 'integer', 'min:1', 'max:999999999999'],
            'split_type' => ['sometimes', 'required', 'string', Rule::enum(SplitType::class)],
            'expense_date' => ['sometimes', 'required', 'date_format:Y-m-d'],
            'splits' => ['sometimes', 'required', 'array', 'min:1', 'max:100'],
            'splits.*.user_id' => ['required_with:splits', 'integer'],
            'splits.*.amount_cents' => ['sometimes', 'nullable', 'integer', 'min:0'],
            'splits.*.percentage_bps' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:10000'],
        ];
    }
}
