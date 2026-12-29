<?php

use App\Models\Household;
use App\Models\User;
use Illuminate\Support\Facades\Broadcast;

Broadcast::channel('household.{householdUuid}', function (User $user, string $householdUuid): bool {
    $household = Household::where('uuid', $householdUuid)->first();

    return $household !== null && $household->hasMember($user);
});
