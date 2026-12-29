<?php

namespace App\Models;

use App\Enums\BillRecurrenceRule;
use App\Enums\BillStatus;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Carbon;
use Illuminate\Support\Str;

/**
 * @property int $id
 * @property string $uuid
 * @property int $household_id
 * @property int $created_by_user_id
 * @property int|null $assigned_to_user_id
 * @property int|null $paid_by_user_id
 * @property int|null $parent_bill_id
 * @property string $title
 * @property string|null $vendor
 * @property string|null $notes
 * @property int $amount_cents
 * @property string $currency_code
 * @property Carbon $due_date
 * @property BillStatus $status
 * @property BillRecurrenceRule $recurrence_rule
 * @property int $recurrence_interval
 * @property int $remind_days_before
 * @property Carbon|null $last_reminded_at
 * @property Carbon|null $paid_at
 * @property Carbon|null $created_at
 * @property Carbon|null $updated_at
 * @property Carbon|null $deleted_at
 */
class Bill extends Model
{
    use SoftDeletes;

    /**
     * @var list<string>
     */
    protected $fillable = [
        'uuid',
        'household_id',
        'created_by_user_id',
        'assigned_to_user_id',
        'paid_by_user_id',
        'parent_bill_id',
        'title',
        'vendor',
        'notes',
        'amount_cents',
        'currency_code',
        'due_date',
        'status',
        'recurrence_rule',
        'recurrence_interval',
        'remind_days_before',
        'last_reminded_at',
        'paid_at',
    ];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'amount_cents' => 'integer',
            'due_date' => 'date',
            'status' => BillStatus::class,
            'recurrence_rule' => BillRecurrenceRule::class,
            'recurrence_interval' => 'integer',
            'remind_days_before' => 'integer',
            'last_reminded_at' => 'datetime',
            'paid_at' => 'datetime',
        ];
    }

    protected static function booted(): void
    {
        static::creating(function (Bill $bill): void {
            if (! $bill->uuid) {
                $bill->uuid = (string) Str::uuid();
            }
        });
    }

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    /**
     * @return BelongsTo<Household, $this>
     */
    public function household(): BelongsTo
    {
        return $this->belongsTo(Household::class);
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function creator(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function assignee(): BelongsTo
    {
        return $this->belongsTo(User::class, 'assigned_to_user_id');
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function paidBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'paid_by_user_id');
    }

    public function isPaid(): bool
    {
        return $this->status === BillStatus::Paid;
    }

    public function isRecurring(): bool
    {
        return $this->recurrence_rule !== BillRecurrenceRule::None;
    }
}
