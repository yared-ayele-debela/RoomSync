<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Carbon;

/**
 * @property int $id
 * @property int $expense_id
 * @property int $user_id
 * @property int $amount_cents
 * @property int|null $percentage_bps
 * @property Carbon|null $created_at
 * @property Carbon|null $updated_at
 */
class ExpenseSplit extends Model
{
    /**
     * @var list<string>
     */
    protected $fillable = [
        'expense_id',
        'user_id',
        'amount_cents',
        'percentage_bps',
    ];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'amount_cents' => 'integer',
            'percentage_bps' => 'integer',
        ];
    }

    /**
     * @return BelongsTo<Expense, $this>
     */
    public function expense(): BelongsTo
    {
        return $this->belongsTo(Expense::class);
    }

    /**
     * @return BelongsTo<User, $this>
     */
    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
