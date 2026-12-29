<?php

namespace App\Services;

use App\Events\HouseholdUpdated;
use App\Models\ActivityEvent;
use App\Models\Household;
use App\Models\User;

class ActivityService
{
    /**
     * @param  array<string, mixed>|null  $metadata
     */
    public function record(
        Household $household,
        ?User $actor,
        string $type,
        string $summary,
        ?string $subjectType = null,
        ?string $subjectUuid = null,
        ?array $metadata = null,
    ): ActivityEvent {
        $event = ActivityEvent::create([
            'household_id' => $household->id,
            'actor_user_id' => $actor?->id,
            'type' => $type,
            'subject_type' => $subjectType,
            'subject_uuid' => $subjectUuid,
            'summary' => $summary,
            'metadata' => $metadata,
        ]);

        [$domain, $action] = array_pad(explode('.', $type, 2), 2, 'updated');
        HouseholdUpdated::dispatchAfterCommit(
            householdUuid: $household->uuid,
            domain: $domain,
            action: $action,
            subjectUuid: $subjectUuid,
        );

        return $event;
    }
}
