<?php

namespace App\Services;

use App\Enums\HouseholdRole;
use App\Models\Household;
use App\Models\HouseholdInvitation;
use App\Models\HouseholdMember;
use App\Models\User;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class InvitationService
{
    public const DEFAULT_EXPIRY_DAYS = 7;

    /**
     * @return array{invitation: HouseholdInvitation, plain_token: string}
     */
    public function createInvitation(
        Household $household,
        User $inviter,
        string $email,
        HouseholdRole $role = HouseholdRole::Member,
        int $expiresInDays = self::DEFAULT_EXPIRY_DAYS,
    ): array {
        $normalizedEmail = mb_strtolower(trim($email));

        $alreadyMember = $household->users()
            ->whereRaw('LOWER(users.email) = ?', [$normalizedEmail])
            ->exists();

        if ($alreadyMember) {
            throw ValidationException::withMessages([
                'email' => ['This user is already a member of the household.'],
            ]);
        }

        $plainToken = bin2hex(random_bytes(32));
        $tokenHash = hash('sha256', $plainToken);

        $invitation = DB::transaction(function () use (
            $household,
            $inviter,
            $normalizedEmail,
            $role,
            $tokenHash,
            $expiresInDays,
        ): HouseholdInvitation {
            // Revoke any previous pending invitation for the same email in this household.
            HouseholdInvitation::where('household_id', $household->id)
                ->where('email', $normalizedEmail)
                ->whereNull('accepted_at')
                ->whereNull('revoked_at')
                ->update(['revoked_at' => now()]);

            return HouseholdInvitation::create([
                'household_id' => $household->id,
                'invited_by' => $inviter->id,
                'email' => $normalizedEmail,
                'role' => $role,
                'token_hash' => $tokenHash,
                'expires_at' => now()->addDays($expiresInDays),
            ]);
        });

        return [
            'invitation' => $invitation->load('inviter'),
            'plain_token' => $plainToken,
        ];
    }

    public function revokeInvitation(HouseholdInvitation $invitation): HouseholdInvitation
    {
        if ($invitation->isAccepted()) {
            throw ValidationException::withMessages([
                'invitation' => ['Cannot revoke an invitation that has already been accepted.'],
            ]);
        }

        if (! $invitation->isRevoked()) {
            $invitation->revoked_at = now();
            $invitation->save();
        }

        return $invitation;
    }

    public function acceptInvitation(User $user, string $plainToken): HouseholdMember
    {
        $tokenHash = hash('sha256', trim($plainToken));

        return DB::transaction(function () use ($user, $tokenHash): HouseholdMember {
            $invitation = HouseholdInvitation::where('token_hash', $tokenHash)
                ->lockForUpdate()
                ->first();

            if (! $invitation) {
                throw ValidationException::withMessages([
                    'token' => ['The invitation token is invalid.'],
                ]);
            }

            if ($invitation->isAccepted()) {
                throw ValidationException::withMessages([
                    'token' => ['This invitation has already been used.'],
                ]);
            }

            if ($invitation->isRevoked()) {
                throw ValidationException::withMessages([
                    'token' => ['This invitation has been revoked.'],
                ]);
            }

            if ($invitation->isExpired()) {
                throw ValidationException::withMessages([
                    'token' => ['This invitation has expired.'],
                ]);
            }

            if (! hash_equals(mb_strtolower($invitation->email), mb_strtolower($user->email))) {
                throw new AuthorizationException('This invitation was issued for a different email address.');
            }

            $alreadyMember = HouseholdMember::where('household_id', $invitation->household_id)
                ->where('user_id', $user->id)
                ->exists();

            if ($alreadyMember) {
                throw ValidationException::withMessages([
                    'token' => ['You are already a member of this household.'],
                ]);
            }

            $member = HouseholdMember::create([
                'household_id' => $invitation->household_id,
                'user_id' => $user->id,
                'role' => $invitation->role,
                'joined_at' => now(),
            ]);

            $invitation->accepted_at = now();
            $invitation->accepted_by = $user->id;
            $invitation->save();

            return $member->load(['household', 'user']);
        });
    }
}
