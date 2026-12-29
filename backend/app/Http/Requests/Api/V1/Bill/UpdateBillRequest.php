<?php

namespace App\Http\Requests\Api\V1\Bill;

use App\Enums\BillRecurrenceRule;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdateBillRequest extends FormRequest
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
            'title' => ['sometimes', 'required', 'string', 'min:1', 'max:140'],
            'vendor' => ['sometimes', 'nullable', 'string', 'max:100'],
            'notes' => ['sometimes', 'nullable', 'string', 'max:1000'],
            'amount_cents' => ['sometimes', 'required', 'integer', 'min:1', 'max:999999999999'],
            'due_date' => ['sometimes', 'required', 'date_format:Y-m-d'],
            'assigned_to_user_id' => ['sometimes', 'nullable', 'integer'],
            'recurrence_rule' => ['sometimes', 'required', 'string', Rule::enum(BillRecurrenceRule::class)],
            'recurrence_interval' => ['sometimes', 'required', 'integer', 'min:1', 'max:365'],
            'remind_days_before' => ['sometimes', 'required', 'integer', 'min:0', 'max:30'],
        ];
    }
}
