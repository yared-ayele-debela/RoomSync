<?php

namespace App\Http\Requests\Api\V1\Bill;

use App\Enums\BillRecurrenceRule;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreBillRequest extends FormRequest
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
            'title' => ['required', 'string', 'min:1', 'max:140'],
            'vendor' => ['sometimes', 'nullable', 'string', 'max:100'],
            'notes' => ['sometimes', 'nullable', 'string', 'max:1000'],
            'amount_cents' => ['required', 'integer', 'min:1', 'max:999999999999'],
            'due_date' => ['required', 'date_format:Y-m-d'],
            'assigned_to_user_id' => ['sometimes', 'nullable', 'integer'],
            'recurrence_rule' => ['sometimes', 'string', Rule::enum(BillRecurrenceRule::class)],
            'recurrence_interval' => ['sometimes', 'integer', 'min:1', 'max:365'],
            'remind_days_before' => ['sometimes', 'integer', 'min:0', 'max:30'],
        ];
    }
}
