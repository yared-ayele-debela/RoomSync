<?php

namespace App\Events;

use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcast;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;
use Illuminate\Support\Facades\DB;

class HouseholdUpdated implements ShouldBroadcast
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public bool $afterCommit = true;

    public readonly string $occurredAt;

    public function __construct(
        public readonly string $householdUuid,
        public readonly string $domain,
        public readonly string $action,
        public readonly ?string $subjectUuid = null,
    ) {
        $this->occurredAt = now()->toIso8601String();
    }

    public static function dispatchAfterCommit(
        string $householdUuid,
        string $domain,
        string $action,
        ?string $subjectUuid = null,
    ): void {
        DB::afterCommit(static function () use ($householdUuid, $domain, $action, $subjectUuid): void {
            self::dispatch($householdUuid, $domain, $action, $subjectUuid);
        });
    }

    /**
     * @return array<int, PrivateChannel>
     */
    public function broadcastOn(): array
    {
        return [
            new PrivateChannel("household.{$this->householdUuid}"),
        ];
    }

    public function broadcastAs(): string
    {
        return 'household.updated';
    }

    /**
     * Minimal notification payload only (clients refetch authorized API data).
     *
     * @return array{household_id: string, domain: string, action: string, subject_id: string|null, occurred_at: string}
     */
    public function broadcastWith(): array
    {
        return [
            'household_id' => $this->householdUuid,
            'domain' => $this->domain,
            'action' => $this->action,
            'subject_id' => $this->subjectUuid,
            'occurred_at' => $this->occurredAt,
        ];
    }
}
