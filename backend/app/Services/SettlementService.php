<?php

namespace App\Services;

use App\Enums\SettlementStatus;
use App\Events\HouseholdUpdated;
use App\Models\Household;
use App\Models\Settlement;
use App\Models\User;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class SettlementService
{
    /**
     * @param  array{
     *     uuid?: string|null,
     *     payer_user_id: int,
     *     payee_user_id: int,
     *     amount_cents: int,
     *     note?: string|null,
     *     settled_at?: string|null,
     * }  $payload
     * @return array{settlement: Settlement, replayed: bool}
     */
    public function recordSettlement(
        Household $household,
        User $actor,
        array $payload,
        ?string $idempotencyKey = null,
    ): array {
        $payerUserId = $payload['payer_user_id'];
        $payeeUserId = $payload['payee_user_id'];
        $amountCents = $payload['amount_cents'];

        if ($payerUserId === $payeeUserId) {
            throw ValidationException::withMessages([
                'payee_user_id' => ['Payer and payee must be different household members.'],
            ]);
        }

        if ($amountCents < 1) {
            throw ValidationException::withMessages([
                'amount_cents' => ['Settlement amount must be at least 1 cent.'],
            ]);
        }

        $this->assertHouseholdMembers($household, $payerUserId, $payeeUserId);

        $normalizedKey = $idempotencyKey !== null && trim($idempotencyKey) !== ''
            ? trim($idempotencyKey)
            : null;
        $note = isset($payload['note']) && trim($payload['note']) !== ''
            ? trim($payload['note'])
            : null;
        $settledAt = isset($payload['settled_at'])
            ? Carbon::parse($payload['settled_at'])
            : now();

        $requestHash = hash('sha256', (string) json_encode([
            'payer_user_id' => $payerUserId,
            'payee_user_id' => $payeeUserId,
            'amount_cents' => $amountCents,
            'note' => $note,
            'settled_at' => $payload['settled_at'] ?? null,
        ]));

        try {
            return DB::transaction(function () use (
                $household,
                $actor,
                $payload,
                $payerUserId,
                $payeeUserId,
                $amountCents,
                $note,
                $settledAt,
                $normalizedKey,
                $requestHash,
            ): array {
                if ($normalizedKey !== null) {
                    $existing = Settlement::withTrashed()
                        ->where('household_id', $household->id)
                        ->where('idempotency_key', $normalizedKey)
                        ->lockForUpdate()
                        ->first();

                    if ($existing !== null) {
                        return $this->resolveIdempotentReplay($existing, $requestHash);
                    }
                }

                $settlement = Settlement::create([
                    'uuid' => $payload['uuid'] ?? null,
                    'household_id' => $household->id,
                    'payer_user_id' => $payerUserId,
                    'payee_user_id' => $payeeUserId,
                    'recorded_by_user_id' => $actor->id,
                    'amount_cents' => $amountCents,
                    'currency_code' => $household->currency_code,
                    'status' => SettlementStatus::Confirmed,
                    'note' => $note,
                    'settled_at' => $settledAt,
                    'idempotency_key' => $normalizedKey,
                    'request_hash' => $requestHash,
                ]);

                HouseholdUpdated::dispatchAfterCommit(
                    householdUuid: $household->uuid,
                    domain: 'settlements',
                    action: 'created',
                    subjectUuid: $settlement->uuid,
                );

                return [
                    'settlement' => $settlement->load(['payer', 'payee', 'recordedBy']),
                    'replayed' => false,
                ];
            });
        } catch (UniqueConstraintViolationException $exception) {
            if ($normalizedKey !== null) {
                $existing = Settlement::withTrashed()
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

    public function deleteSettlement(Settlement $settlement): void
    {
        DB::transaction(function () use ($settlement): void {
            $householdUuid = $settlement->household?->uuid;
            $settlementUuid = $settlement->uuid;
            $settlement->delete();

            if ($householdUuid !== null) {
                HouseholdUpdated::dispatchAfterCommit(
                    householdUuid: $householdUuid,
                    domain: 'settlements',
                    action: 'deleted',
                    subjectUuid: $settlementUuid,
                );
            }
        });
    }

    private function assertHouseholdMembers(
        Household $household,
        int $payerUserId,
        int $payeeUserId,
    ): void {
        /** @var list<int> $memberIds */
        $memberIds = $household->members()
            ->whereIn('user_id', [$payerUserId, $payeeUserId])
            ->pluck('user_id')
            ->map(static fn (mixed $id): int => (int) $id)
            ->all();

        $lookup = array_flip($memberIds);

        if (! isset($lookup[$payerUserId])) {
            throw ValidationException::withMessages([
                'payer_user_id' => ['The payer must be a member of this household.'],
            ]);
        }

        if (! isset($lookup[$payeeUserId])) {
            throw ValidationException::withMessages([
                'payee_user_id' => ['The payee must be a member of this household.'],
            ]);
        }
    }

    /**
     * @return array{settlement: Settlement, replayed: bool}
     */
    private function resolveIdempotentReplay(Settlement $existing, string $requestHash): array
    {
        if ($existing->request_hash !== null && ! hash_equals($existing->request_hash, $requestHash)) {
            throw new ConflictHttpException(
                'Idempotency key was already used with a different settlement payload.',
            );
        }

        return [
            'settlement' => $existing->load(['payer', 'payee', 'recordedBy']),
            'replayed' => true,
        ];
    }
}
