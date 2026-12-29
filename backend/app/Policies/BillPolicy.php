<?php

namespace App\Policies;

use App\Models\Bill;
use App\Models\Household;
use App\Models\User;

class BillPolicy
{
    public function viewAny(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function view(User $user, Bill $bill, Household $household): bool
    {
        return $bill->household_id === $household->id
            && $household->hasMember($user);
    }

    public function create(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function pay(User $user, Bill $bill, Household $household): bool
    {
        return $bill->household_id === $household->id
            && $household->hasMember($user);
    }

    public function reopen(User $user, Bill $bill, Household $household): bool
    {
        return $bill->household_id === $household->id
            && $household->hasMember($user);
    }

    public function update(User $user, Bill $bill, Household $household): bool
    {
        if ($bill->household_id !== $household->id || ! $household->hasMember($user)) {
            return false;
        }

        return $household->isOwner($user)
            || $bill->created_by_user_id === $user->id
            || $bill->assigned_to_user_id === $user->id;
    }

    public function delete(User $user, Bill $bill, Household $household): bool
    {
        return $this->update($user, $bill, $household);
    }
}
