<?php

namespace App\Policies;

use App\Models\Chore;
use App\Models\Household;
use App\Models\User;

class ChorePolicy
{
    public function viewAny(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function view(User $user, Chore $chore, Household $household): bool
    {
        return $chore->household_id === $household->id
            && $household->hasMember($user);
    }

    public function create(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function complete(User $user, Chore $chore, Household $household): bool
    {
        return $chore->household_id === $household->id
            && $household->hasMember($user);
    }

    public function reopen(User $user, Chore $chore, Household $household): bool
    {
        return $chore->household_id === $household->id
            && $household->hasMember($user);
    }

    public function update(User $user, Chore $chore, Household $household): bool
    {
        if ($chore->household_id !== $household->id || ! $household->hasMember($user)) {
            return false;
        }

        return $household->isOwner($user)
            || $chore->created_by_user_id === $user->id
            || $chore->assigned_to_user_id === $user->id;
    }

    public function delete(User $user, Chore $chore, Household $household): bool
    {
        return $this->update($user, $chore, $household);
    }
}
