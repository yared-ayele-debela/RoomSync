<?php

namespace App\Policies;

use App\Models\Household;
use App\Models\Settlement;
use App\Models\User;

class SettlementPolicy
{
    public function viewAny(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function create(
        User $user,
        Household $household,
        int $payerUserId,
        int $payeeUserId,
    ): bool {
        if (! $household->hasMember($user)) {
            return false;
        }

        return $household->isOwner($user)
            || $user->id === $payerUserId
            || $user->id === $payeeUserId;
    }

    public function delete(User $user, Settlement $settlement, Household $household): bool
    {
        if ($settlement->household_id !== $household->id || ! $household->hasMember($user)) {
            return false;
        }

        return $household->isOwner($user)
            || $user->id === $settlement->payer_user_id
            || $user->id === $settlement->payee_user_id
            || $user->id === $settlement->recorded_by_user_id;
    }
}
