<?php

namespace App\Services;

use App\Enums\SplitType;
use App\Events\HouseholdUpdated;
use App\Models\Expense;
use App\Models\ExpenseSplit;
use App\Models\Household;
use App\Models\User;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class ExpenseService
{
    public function __construct(private readonly SplitCalculator $splitCalculator) {}

    /**
     * @param  array{
     *     uuid?: string|null,
     *     paid_by_user_id: int,
     *     title: string,
     *     description?: string|null,
     *     category?: string|null,
     *     amount_cents: int,
     *     split_type: SplitType,
     *     expense_date: string,
     *     splits: list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>,
     * }  $payload
     * @return array{expense: Expense, replayed: bool}
     */
    public function createExpense(
        Household $household,
        User $actor,
        array $payload,
        ?string $idempotencyKey = null,
    ): array {
        $normalizedKey = $idempotencyKey !== null && trim($idempotencyKey) !== ''
            ? trim($idempotencyKey)
            : null;

        $calculatedSplits = $this->splitCalculator->calculate(
            splitType: $payload['split_type'],
            totalAmountCents: $payload['amount_cents'],
            rawSplits: $payload['splits'],
        );

        $this->assertHouseholdMembers(
            household: $household,
            paidByUserId: $payload['paid_by_user_id'],
            participantUserIds: array_column($calculatedSplits, 'user_id'),
        );

        $requestHash = $this->computeRequestHash($payload, $calculatedSplits);

        try {
            return DB::transaction(function () use (
                $household,
                $actor,
                $payload,
                $calculatedSplits,
                $normalizedKey,
                $requestHash,
            ): array {
                if ($normalizedKey !== null) {
                    $existing = Expense::withTrashed()
                        ->where('household_id', $household->id)
                        ->where('idempotency_key', $normalizedKey)
                        ->lockForUpdate()
                        ->first();

                    if ($existing !== null) {
                        return $this->resolveIdempotentReplay($existing, $requestHash);
                    }
                }

                $expense = Expense::create([
                    'uuid' => $payload['uuid'] ?? null,
                    'household_id' => $household->id,
                    'paid_by_user_id' => $payload['paid_by_user_id'],
                    'created_by_user_id' => $actor->id,
                    'title' => trim($payload['title']),
                    'description' => isset($payload['description']) ? trim($payload['description']) : null,
                    'category' => isset($payload['category']) ? mb_strtolower(trim($payload['category'])) : null,
                    'amount_cents' => $payload['amount_cents'],
                    'currency_code' => $household->currency_code,
                    'split_type' => $payload['split_type'],
                    'expense_date' => $payload['expense_date'],
                    'idempotency_key' => $normalizedKey,
                    'request_hash' => $requestHash,
                ]);

                $this->persistSplits($expense, $calculatedSplits);

                HouseholdUpdated::dispatchAfterCommit(
                    householdUuid: $household->uuid,
                    domain: 'expenses',
                    action: 'created',
                    subjectUuid: $expense->uuid,
                );

                return [
                    'expense' => $expense->load(['paidBy', 'createdBy', 'splits.user']),
                    'replayed' => false,
                ];
            });
        } catch (UniqueConstraintViolationException $exception) {
            if ($normalizedKey !== null) {
                $existing = Expense::withTrashed()
                    ->where('household_id', $household->id)
                    ->where('idempotency_key', $normalizedKey)
                    ->first();

                if ($existing !== null) {
                    return $this->resolveIdempotentReplay($existing, $requestHash);
                }
            }

            throw $exception;
        }
    }

    /**
     * @param  array{
     *     paid_by_user_id?: int,
     *     title?: string,
     *     description?: string|null,
     *     category?: string|null,
     *     amount_cents?: int,
     *     split_type?: SplitType,
     *     expense_date?: string,
     *     splits?: list<array{user_id: int, amount_cents?: int|null, percentage_bps?: int|null}>,
     * }  $payload
     */
    public function updateExpense(
        Household $household,
        Expense $expense,
        array $payload,
    ): Expense {
        return DB::transaction(function () use ($household, $expense, $payload): Expense {
            $lockedExpense = Expense::where('id', $expense->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            $paidByUserId = $payload['paid_by_user_id'] ?? $lockedExpense->paid_by_user_id;
            $amountCents = $payload['amount_cents'] ?? $lockedExpense->amount_cents;
            $splitType = $payload['split_type'] ?? $lockedExpense->split_type;

            $needsSplitRecalculation = array_key_exists('splits', $payload)
                || array_key_exists('amount_cents', $payload)
                || array_key_exists('split_type', $payload);

            $calculatedSplits = null;
            $participantIds = [];

            if ($needsSplitRecalculation) {
                if (array_key_exists('splits', $payload)) {
                    $rawSplits = $payload['splits'];
                } elseif ($splitType === SplitType::Custom || array_key_exists('split_type', $payload)) {
                    throw ValidationException::withMessages([
                        'splits' => ['Splits must be provided when changing split_type or updating a custom split amount.'],
                    ]);
                } else {
                    $existingSplits = $lockedExpense->splits()->orderBy('user_id')->get();
                    $rawSplits = $existingSplits->map(
                        static fn (ExpenseSplit $split): array => [
                            'user_id' => $split->user_id,
                            'amount_cents' => $split->amount_cents,
                            'percentage_bps' => $split->percentage_bps,
                        ],
                    )->values()->all();
                }

                $calculatedSplits = $this->splitCalculator->calculate(
                    splitType: $splitType,
                    totalAmountCents: $amountCents,
                    rawSplits: $rawSplits,
                );
                $participantIds = array_column($calculatedSplits, 'user_id');
            }

            $this->assertHouseholdMembers(
                household: $household,
                paidByUserId: $paidByUserId,
                participantUserIds: $participantIds,
            );

            $lockedExpense->paid_by_user_id = $paidByUserId;
            $lockedExpense->amount_cents = $amountCents;
            $lockedExpense->split_type = $splitType;

            if (array_key_exists('title', $payload)) {
                $lockedExpense->title = trim($payload['title']);
            }
            if (array_key_exists('description', $payload)) {
                $lockedExpense->description = $payload['description'] !== null
                    ? trim($payload['description'])
                    : null;
            }
            if (array_key_exists('category', $payload)) {
                $lockedExpense->category = $payload['category'] !== null
                    ? mb_strtolower(trim($payload['category']))
                    : null;
            }
            if (array_key_exists('expense_date', $payload)) {
                $lockedExpense->expense_date = Carbon::parse($payload['expense_date']);
            }

            $lockedExpense->save();

            if ($calculatedSplits !== null) {
                $lockedExpense->splits()->delete();
                $this->persistSplits($lockedExpense, $calculatedSplits);
            }

            HouseholdUpdated::dispatchAfterCommit(
                householdUuid: $household->uuid,
                domain: 'expenses',
                action: 'updated',
                subjectUuid: $lockedExpense->uuid,
            );

            return $lockedExpense->load(['paidBy', 'createdBy', 'splits.user']);
        });
    }

    public function deleteExpense(Expense $expense): void
    {
        DB::transaction(function () use ($expense): void {
            $householdUuid = $expense->household?->uuid;
            $expenseUuid = $expense->uuid;
            $expense->delete();

            if ($householdUuid !== null) {
                HouseholdUpdated::dispatchAfterCommit(
                    householdUuid: $householdUuid,
                    domain: 'expenses',
                    action: 'deleted',
                    subjectUuid: $expenseUuid,
                );
            }
        });
    }

    /**
     * @param  list<int>  $participantUserIds
     */
    private function assertHouseholdMembers(
        Household $household,
        int $paidByUserId,
        array $participantUserIds,
    ): void {
        $requiredUserIds = array_values(array_unique([$paidByUserId, ...$participantUserIds]));

        /** @var list<int> $memberIds */
        $memberIds = $household->members()
            ->whereIn('user_id', $requiredUserIds)
            ->pluck('user_id')
            ->map(static fn (mixed $id): int => (int) $id)
            ->all();

        $memberLookup = array_flip($memberIds);

        if (! isset($memberLookup[$paidByUserId])) {
            throw ValidationException::withMessages([
                'paid_by_user_id' => ['The payer must be a member of this household.'],
            ]);
        }

        foreach ($participantUserIds as $userId) {
            if (! isset($memberLookup[$userId])) {
                throw ValidationException::withMessages([
                    'splits' => ['All split participants must belong to this household.'],
                ]);
            }
        }
    }

    /**
     * @param  list<array{user_id: int, amount_cents: int, percentage_bps: int|null}>  $calculatedSplits
     */
    private function persistSplits(Expense $expense, array $calculatedSplits): void
    {
        $now = now();
        $rows = array_map(
            static fn (array $split): array => [
                'expense_id' => $expense->id,
                'user_id' => $split['user_id'],
                'amount_cents' => $split['amount_cents'],
                'percentage_bps' => $split['percentage_bps'],
                'created_at' => $now,
                'updated_at' => $now,
            ],
            $calculatedSplits,
        );

        ExpenseSplit::insert($rows);
    }

    /**
     * @param  array{
     *     paid_by_user_id: int,
     *     title: string,
     *     description?: string|null,
     *     category?: string|null,
     *     amount_cents: int,
     *     split_type: SplitType,
     *     expense_date: string,
     * }  $payload
     * @param  list<array{user_id: int, amount_cents: int, percentage_bps: int|null}>  $calculatedSplits
     */
    private function computeRequestHash(array $payload, array $calculatedSplits): string
    {
        $canonical = [
            'paid_by_user_id' => $payload['paid_by_user_id'],
            'title' => trim($payload['title']),
            'description' => isset($payload['description']) ? trim($payload['description']) : null,
            'category' => isset($payload['category']) ? mb_strtolower(trim($payload['category'])) : null,
            'amount_cents' => $payload['amount_cents'],
            'split_type' => $payload['split_type']->value,
            'expense_date' => $payload['expense_date'],
            'splits' => $calculatedSplits,
        ];

        return hash('sha256', (string) json_encode($canonical));
    }

    /**
     * @return array{expense: Expense, replayed: bool}
     */
    private function resolveIdempotentReplay(Expense $existing, string $requestHash): array
    {
        if ($existing->request_hash !== null && ! hash_equals($existing->request_hash, $requestHash)) {
            throw new ConflictHttpException(
                'Idempotency key was already used with a different expense payload.',
            );
        }

        return [
            'expense' => $existing->load(['paidBy', 'createdBy', 'splits.user']),
            'replayed' => true,
        ];
    }
}
