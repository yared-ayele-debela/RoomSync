<?php

namespace App\Models;

use App\Enums\ChoreStatus;
use App\Enums\RecurrenceRule;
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
 * @property int|null $completed_by_user_id
 * @property int|null $parent_chore_id
 * @property string $title
 * @property string|null $description
 * @property ChoreStatus $status
 * @property Carbon|null $due_date
 * @property RecurrenceRule $recurrence_rule
 * @property int $recurrence_interval
 * @property Carbon|null $completed_at
 * @property Carbon|null $created_at
 * @property Carbon|null $updated_at
 * @property Carbon|null $deleted_at
 */
class Chore extends Model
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
        'completed_by_user_id',
        'parent_chore_id',
        'title',
        'description',
        'status',
        'due_date',
        'recurrence_rule',
        'recurrence_interval',
        'completed_at',
    ];

    /**
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'status' => ChoreStatus::class,
            'due_date' => 'date',
            'recurrence_rule' => RecurrenceRule::class,
            'recurrence_interval' => 'integer',
            'completed_at' => 'datetime',
        ];
    }

    protected static function booted(): void
    {
        static::creating(function (Chore $chore): void {
            if (! $chore->uuid) {
                $chore->uuid = (string) Str::uuid();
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
    public function completedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'completed_by_user_id');
    }

    public function isRecurring(): bool
    {
        return $this->recurrence_rule !== RecurrenceRule::None;
    }

    public function isCompleted(): bool
    {
        return $this->status === ChoreStatus::Completed;
    }
}
