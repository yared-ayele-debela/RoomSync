<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Shopping\StoreShoppingListRequest;
use App\Http\Requests\Api\V1\Shopping\UpdateShoppingListRequest;
use App\Http\Resources\Api\V1\ShoppingListResource;
use App\Models\Household;
use App\Models\ShoppingList;
use App\Models\User;
use App\Services\ShoppingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;

class ShoppingListController extends Controller
{
    public function __construct(private readonly ShoppingService $shoppingService) {}

    public function index(Request $request, Household $household): AnonymousResourceCollection
    {
        Gate::authorize('viewAny', [ShoppingList::class, $household]);

        $query = $household->shoppingLists()
            ->withCount([
                'items',
                'items as unchecked_items_count' => static fn ($q) => $q->where('is_checked', false),
            ]);

        if (! $request->boolean('include_archived')) {
            $query->where('is_archived', false);
        }

        $lists = $query->orderByDesc('updated_at')->orderByDesc('id')->get();

        return ShoppingListResource::collection($lists);
    }

    public function store(StoreShoppingListRequest $request, Household $household): JsonResponse
    {
        Gate::authorize('create', [ShoppingList::class, $household]);

        /** @var User $user */
        $user = $request->user();

        /** @var array{name: string} $validated */
        $validated = $request->validated();

        $list = $this->shoppingService->createList($household, $user, $validated['name']);

        return (new ShoppingListResource($list))
            ->response()
            ->setStatusCode(201);
    }

    public function show(Household $household, ShoppingList $shoppingList): ShoppingListResource
    {
        Gate::authorize('view', [$shoppingList, $household]);

        $shoppingList->load([
            'items' => static fn ($q) => $q
                ->with(['addedBy', 'checkedBy'])
                ->orderBy('is_checked')
                ->orderByDesc('id'),
        ])->loadCount([
            'items',
            'items as unchecked_items_count' => static fn ($q) => $q->where('is_checked', false),
        ]);

        return new ShoppingListResource($shoppingList);
    }

    public function update(
        UpdateShoppingListRequest $request,
        Household $household,
        ShoppingList $shoppingList,
    ): ShoppingListResource {
        Gate::authorize('update', [$shoppingList, $household]);

        /** @var array{name?: string, is_archived?: bool} $validated */
        $validated = $request->validated();

        $updated = $this->shoppingService->updateList($shoppingList, $validated);

        return new ShoppingListResource($updated);
    }

    public function destroy(
        Request $request,
        Household $household,
        ShoppingList $shoppingList,
    ): Response {
        Gate::authorize('delete', [$shoppingList, $household]);

        /** @var User $user */
        $user = $request->user();

        $this->shoppingService->deleteList($household, $user, $shoppingList);

        return response()->noContent();
    }
}
