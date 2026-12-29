<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Shopping\StoreShoppingItemRequest;
use App\Http\Requests\Api\V1\Shopping\UpdateShoppingItemRequest;
use App\Http\Resources\Api\V1\ShoppingItemResource;
use App\Models\Household;
use App\Models\ShoppingItem;
use App\Models\ShoppingList;
use App\Models\User;
use App\Services\ShoppingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Gate;

class ShoppingItemController extends Controller
{
    public function __construct(private readonly ShoppingService $shoppingService) {}

    public function store(
        StoreShoppingItemRequest $request,
        Household $household,
        ShoppingList $shoppingList,
    ): JsonResponse {
        Gate::authorize('manageItems', [$shoppingList, $household]);

        /** @var User $user */
        $user = $request->user();

        /** @var array{name: string, quantity?: string|null, notes?: string|null} $validated */
        $validated = $request->validated();

        $item = $this->shoppingService->addItem($household, $shoppingList, $user, $validated);

        return (new ShoppingItemResource($item))
            ->response()
            ->setStatusCode(201);
    }

    public function update(
        UpdateShoppingItemRequest $request,
        Household $household,
        ShoppingList $shoppingList,
        ShoppingItem $item,
    ): ShoppingItemResource {
        Gate::authorize('manageItems', [$shoppingList, $household]);

        /** @var User $user */
        $user = $request->user();

        /** @var array{name?: string, quantity?: string|null, notes?: string|null, is_checked?: bool} $validated */
        $validated = $request->validated();

        $updated = $this->shoppingService->updateItem(
            household: $household,
            list: $shoppingList,
            item: $item,
            actor: $user,
            payload: $validated,
        );

        return new ShoppingItemResource($updated);
    }

    public function destroy(
        Household $household,
        ShoppingList $shoppingList,
        ShoppingItem $item,
    ): Response {
        Gate::authorize('manageItems', [$shoppingList, $household]);

        $this->shoppingService->deleteItem($item);

        return response()->noContent();
    }
}
