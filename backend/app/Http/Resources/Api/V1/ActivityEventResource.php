<?php

namespace App\Http\Resources\Api\V1;

use App\Models\ActivityEvent;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin ActivityEvent
 */
class ActivityEventResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->uuid,
            'type' => $this->type,
            'subject_type' => $this->subject_type,
            'subject_uuid' => $this->subject_uuid,
            'summary' => $this->summary,
            'metadata' => $this->metadata,
            'actor' => new UserResource($this->whenLoaded('actor')),
            'created_at' => $this->created_at->toIso8601String(),
        ];
    }
}
