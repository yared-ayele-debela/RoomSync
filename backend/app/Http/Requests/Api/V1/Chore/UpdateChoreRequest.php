<?php

namespace App\Http\Requests\Api\V1\Chore;

use App\Enums\RecurrenceRule;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class UpdateChoreRequest extends FormRequest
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
            'description' => ['sometimes', 'nullable', 'string', 'max:1000'],
            'assigned_to_user_id' => ['sometimes', 'nullable', 'integer'],
            'due_date' => ['sometimes', 'nullable', 'date_format:Y-m-d'],
            'recurrence_rule' => ['sometimes', 'required', 'string', Rule::enum(RecurrenceRule::class)],
            'recurrence_interval' => ['sometimes', 'required', 'integer', 'min:1', 'max:365'],
        ];
    }
}
