<?php

namespace App\Policies;

use App\Models\Household;
use App\Models\ShoppingList;
use App\Models\User;

class ShoppingListPolicy
{
    public function viewAny(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function view(User $user, ShoppingList $shoppingList, Household $household): bool
    {
        return $shoppingList->household_id === $household->id
            && $household->hasMember($user);
    }

    public function create(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function update(User $user, ShoppingList $shoppingList, Household $household): bool
    {
        return $shoppingList->household_id === $household->id
            && $household->hasMember($user);
    }

    public function manageItems(User $user, ShoppingList $shoppingList, Household $household): bool
    {
        return $shoppingList->household_id === $household->id
            && $household->hasMember($user);
    }

    public function delete(User $user, ShoppingList $shoppingList, Household $household): bool
    {
        if ($shoppingList->household_id !== $household->id || ! $household->hasMember($user)) {
            return false;
        }

        return $household->isOwner($user)
            || $shoppingList->created_by_user_id === $user->id;
    }
}
