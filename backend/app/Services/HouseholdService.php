<?php

namespace App\Services;

use App\Enums\HouseholdRole;
use App\Models\Household;
use App\Models\HouseholdMember;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class HouseholdService
{
    public function createHousehold(
        User $creator,
        string $name,
        string $currencyCode = 'USD',
    ): Household {
        return DB::transaction(function () use ($creator, $name, $currencyCode): Household {
            $household = Household::create([
                'name' => trim($name),
                'currency_code' => strtoupper(trim($currencyCode)),
                'created_by' => $creator->id,
            ]);

            HouseholdMember::create([
                'household_id' => $household->id,
                'user_id' => $creator->id,
                'role' => HouseholdRole::Owner,
                'joined_at' => now(),
            ]);

            return $household->load(['members.user']);
        });
    }

    public function updateHousehold(
        Household $household,
        ?string $name = null,
        ?string $currencyCode = null,
    ): Household {
        if ($name !== null) {
            $household->name = trim($name);
        }

        if ($currencyCode !== null) {
            $household->currency_code = strtoupper(trim($currencyCode));
        }

        $household->save();

        return $household->fresh(['members.user']) ?? $household;
    }

    public function updateMemberRole(
        Household $household,
        HouseholdMember $member,
        HouseholdRole $newRole,
    ): HouseholdMember {
        return DB::transaction(function () use ($household, $member, $newRole): HouseholdMember {
            $lockedMember = HouseholdMember::where('id', $member->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if ($lockedMember->role === HouseholdRole::Owner && $newRole !== HouseholdRole::Owner) {
                $ownerCount = HouseholdMember::where('household_id', $household->id)
                    ->where('role', HouseholdRole::Owner->value)
                    ->lockForUpdate()
                    ->count();

                if ($ownerCount <= 1) {
                    throw ValidationException::withMessages([
                        'role' => ['Cannot demote the last owner of a household.'],
                    ]);
                }
            }

            $lockedMember->role = $newRole;
            $lockedMember->save();

            return $lockedMember->load('user');
        });
    }

    public function removeMember(Household $household, HouseholdMember $member): void
    {
        DB::transaction(function () use ($household, $member): void {
            $lockedMember = HouseholdMember::where('id', $member->id)
                ->where('household_id', $household->id)
                ->lockForUpdate()
                ->firstOrFail();

            if ($lockedMember->role === HouseholdRole::Owner) {
                $ownerCount = HouseholdMember::where('household_id', $household->id)
                    ->where('role', HouseholdRole::Owner->value)
                    ->lockForUpdate()
                    ->count();

                if ($ownerCount <= 1) {
                    throw ValidationException::withMessages([
                        'member' => ['Cannot remove the last owner of a household. Promote another owner first.'],
                    ]);
                }
            }

            $lockedMember->delete();
        });
    }
}
