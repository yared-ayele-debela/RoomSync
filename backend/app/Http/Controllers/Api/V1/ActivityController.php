<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\Api\V1\ActivityEventResource;
use App\Models\Household;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\Gate;

class ActivityController extends Controller
{
    public function __invoke(Request $request, Household $household): AnonymousResourceCollection
    {
        Gate::authorize('view', $household);

        $perPage = min(max((int) $request->integer('per_page', 30), 1), 100);

        $events = $household->activityEvents()
            ->with('actor')
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->paginate($perPage);

        return ActivityEventResource::collection($events);
    }
}
