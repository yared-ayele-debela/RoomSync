<?php

namespace App\Services;

use App\Models\Household;
use App\Models\ShoppingItem;
use App\Models\ShoppingList;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class ShoppingService
{
    public function __construct(private readonly ActivityService $activityService) {}

    public function createList(Household $household, User $actor, string $name): ShoppingList
    {
        return DB::transaction(function () use ($household, $actor, $name): ShoppingList {
            $list = ShoppingList::create([
                'household_id' => $household->id,
                'created_by_user_id' => $actor->id,
                'name' => trim($name),
                'is_archived' => false,
            ]);

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'shopping_list.created',
                summary: "{$actor->name} created shopping list \"{$list->name}\"",
                subjectType: 'shopping_list',
                subjectUuid: $list->uuid,
            );

            return $list->loadCount([
                'items',
                'items as unchecked_items_count' => static fn ($q) => $q->where('is_checked', false),
            ]);
        });
    }

    /**
     * @param  array{name?: string, is_archived?: bool}  $payload
     */
    public function updateList(ShoppingList $list, array $payload): ShoppingList
    {
        if (array_key_exists('name', $payload)) {
            $list->name = trim($payload['name']);
        }
        if (array_key_exists('is_archived', $payload)) {
            $list->is_archived = $payload['is_archived'];
        }
        $list->save();

        return $list->loadCount([
            'items',
            'items as unchecked_items_count' => static fn ($q) => $q->where('is_checked', false),
        ]);
    }

    public function deleteList(Household $household, User $actor, ShoppingList $list): void
    {
        DB::transaction(function () use ($household, $actor, $list): void {
            $name = $list->name;
            $uuid = $list->uuid;
            $list->delete();

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'shopping_list.deleted',
                summary: "{$actor->name} deleted shopping list \"{$name}\"",
                subjectType: 'shopping_list',
                subjectUuid: $uuid,
            );
        });
    }

    /**
     * @param  array{name: string, quantity?: string|null, notes?: string|null}  $payload
     */
    public function addItem(
        Household $household,
        ShoppingList $list,
        User $actor,
        array $payload,
    ): ShoppingItem {
        return DB::transaction(function () use ($household, $list, $actor, $payload): ShoppingItem {
            $item = ShoppingItem::create([
                'shopping_list_id' => $list->id,
                'added_by_user_id' => $actor->id,
                'name' => trim($payload['name']),
                'quantity' => isset($payload['quantity']) && trim($payload['quantity']) !== ''
                    ? trim($payload['quantity'])
                    : null,
                'notes' => isset($payload['notes']) && trim($payload['notes']) !== ''
                    ? trim($payload['notes'])
                    : null,
                'is_checked' => false,
            ]);

            $this->activityService->record(
                household: $household,
                actor: $actor,
                type: 'shopping_item.added',
                summary: "{$actor->name} added \"{$item->name}\" to {$list->name}",
                subjectType: 'shopping_item',
                subjectUuid: $item->uuid,
                metadata: ['shopping_list_uuid' => $list->uuid],
            );

            return $item->load(['addedBy', 'checkedBy']);
        });
    }

    /**
     * @param  array{name?: string, quantity?: string|null, notes?: string|null, is_checked?: bool}  $payload
     */
    public function updateItem(
        Household $household,
        ShoppingList $list,
        ShoppingItem $item,
        User $actor,
        array $payload,
    ): ShoppingItem {
        return DB::transaction(function () use ($household, $list, $item, $actor, $payload): ShoppingItem {
            $wasChecked = $item->is_checked;

            if (array_key_exists('name', $payload)) {
                $item->name = trim($payload['name']);
            }
            if (array_key_exists('quantity', $payload)) {
                $item->quantity = $payload['quantity'] !== null && trim($payload['quantity']) !== ''
                    ? trim($payload['quantity'])
                    : null;
            }
            if (array_key_exists('notes', $payload)) {
                $item->notes = $payload['notes'] !== null && trim($payload['notes']) !== ''
                    ? trim($payload['notes'])
                    : null;
            }
            if (array_key_exists('is_checked', $payload)) {
                $item->is_checked = $payload['is_checked'];
                if ($item->is_checked && ! $wasChecked) {
                    $item->checked_by_user_id = $actor->id;
                    $item->checked_at = now();
                } elseif (! $item->is_checked) {
                    $item->checked_by_user_id = null;
                    $item->checked_at = null;
                }
            }

            $item->save();

            if (! $wasChecked && $item->is_checked) {
                $this->activityService->record(
                    household: $household,
                    actor: $actor,
                    type: 'shopping_item.checked',
                    summary: "{$actor->name} checked off \"{$item->name}\" on {$list->name}",
                    subjectType: 'shopping_item',
                    subjectUuid: $item->uuid,
                    metadata: ['shopping_list_uuid' => $list->uuid],
                );
            }

            return $item->load(['addedBy', 'checkedBy']);
        });
    }

    public function deleteItem(ShoppingItem $item): void
    {
        $item->delete();
    }
}
