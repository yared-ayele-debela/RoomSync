<?php

namespace App\Models;

use App\Enums\SplitType;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Carbon;
use Illuminate\Support\Str;

/**
 * @property int $id
 * @property string $uuid
 * @property int $household_id
 * @property int $paid_by_user_id
 * @property int $created_by_user_id
 * @property string $title
 * @property string|null $description
 * @property string|null $category
 * @property int $amount_cents
 * @property string $currency_code
 * @property SplitType $split_type
 * @property Carbon $expense_date
 * @property string|null $idempotency_key
 * @property string|null $request_hash
 * @property Carbon|null $created_at
 * @property Carbon|null $updated_at
 * @property Carbon|null $deleted_at
 */
class Expense extends Model
{
    use SoftDeletes;

    /**
     * @var list<string>
     */
    protected $fillable = [
        'uuid',
        'household_id',
        'paid_by_user_id',
        'created_by_user_id',
        'title',
        'description',
        'category',
        'amount_cents',
        'currency_code',
        'split_type',
        'expense_date',
        'idempotency_key',
        'request_hash',
    ];

    /**
     * @var list<string>
     */
    protected $hidden = [
        'request_hash',
    ];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'amount_cents' => 'integer',
            'split_type' => SplitType::class,
            'expense_date' => 'date',
        ];
    }

    protected static function booted(): void
    {
        static::creating(function (Expense $expense): void {
            if (! $expense->uuid) {
                $expense->uuid = (string) Str::uuid();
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
    public function paidBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'paid_by_user_id');
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }

    /**
     * @return HasMany<ExpenseSplit, $this>
     */
    public function splits(): HasMany
    {
        return $this->hasMany(ExpenseSplit::class);
    }
}
