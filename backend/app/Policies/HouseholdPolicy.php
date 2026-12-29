<?php

namespace App\Policies;

use App\Models\Household;
use App\Models\HouseholdMember;
use App\Models\User;

class HouseholdPolicy
{
    public function view(User $user, Household $household): bool
    {
        return $household->hasMember($user);
    }

    public function update(User $user, Household $household): bool
    {
        return $household->isOwner($user);
    }

    public function manageMembers(User $user, Household $household): bool
    {
        return $household->isOwner($user);
    }

    public function manageInvitations(User $user, Household $household): bool
    {
        return $household->isOwner($user);
    }

    public function removeMember(User $user, Household $household, HouseholdMember $member): bool
    {
        if ($member->household_id !== $household->id) {
            return false;
        }

        return $household->isOwner($user) || $member->user_id === $user->id;
    }
}
