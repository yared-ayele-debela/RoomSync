<?php

namespace App\Policies;

use App\Models\Expense;
use App\Models\Household;
use App\Models\User;

class ExpensePolicy
{
    public function viewAny(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function view(User $user, Expense $expense, Household $household): bool
    {
        return $expense->household_id === $household->id
            && $household->hasMember($user);
    }

    public function create(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function update(User $user, Expense $expense, Household $household): bool
    {
        if ($expense->household_id !== $household->id || ! $household->hasMember($user)) {
            return false;
        }

        return $household->isOwner($user)
            || $expense->created_by_user_id === $user->id
            || $expense->paid_by_user_id === $user->id;
    }

    public function delete(User $user, Expense $expense, Household $household): bool
    {
        return $this->update($user, $expense, $household);
    }
}
