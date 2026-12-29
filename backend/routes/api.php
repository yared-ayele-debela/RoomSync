<?php

use App\Http\Controllers\Api\V1\ActivityController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\BalanceController;
use App\Http\Controllers\Api\V1\BillController;
use App\Http\Controllers\Api\V1\ChoreController;
use App\Http\Controllers\Api\V1\ExpenseController;
use App\Http\Controllers\Api\V1\HealthController;
use App\Http\Controllers\Api\V1\HouseholdController;
use App\Http\Controllers\Api\V1\HouseholdInvitationController;
use App\Http\Controllers\Api\V1\HouseholdMemberController;
use App\Http\Controllers\Api\V1\SettlementController;
use App\Http\Controllers\Api\V1\ShoppingItemController;
use App\Http\Controllers\Api\V1\ShoppingListController;
use Illuminate\Support\Facades\Route;

Route::get('/health', HealthController::class)->name('api.v1.health');

Route::prefix('auth')->group(function (): void {
    Route::post('/register', [AuthController::class, 'register'])
        ->middleware('throttle:10,1')
        ->name('api.v1.auth.register');

    Route::post('/login', [AuthController::class, 'login'])
        ->middleware('throttle:10,1')
        ->name('api.v1.auth.login');

    Route::middleware('auth:sanctum')->group(function (): void {
        Route::post('/logout', [AuthController::class, 'logout'])->name('api.v1.auth.logout');
        Route::get('/me', [AuthController::class, 'me'])->name('api.v1.auth.me');
        Route::patch('/profile', [AuthController::class, 'updateProfile'])->name('api.v1.auth.profile.update');
        Route::patch('/password', [AuthController::class, 'updatePassword'])
            ->middleware('throttle:10,1')
            ->name('api.v1.auth.password.update');
    });
});

Route::middleware('auth:sanctum')->group(function (): void {
    Route::post('/invitations/accept', [HouseholdInvitationController::class, 'accept'])
        ->middleware('throttle:10,1')
        ->name('api.v1.invitations.accept');

    Route::get('/households', [HouseholdController::class, 'index'])->name('api.v1.households.index');
    Route::post('/households', [HouseholdController::class, 'store'])->name('api.v1.households.store');

    Route::scopeBindings()->group(function (): void {
        Route::get('/households/{household}', [HouseholdController::class, 'show'])
            ->name('api.v1.households.show');
        Route::patch('/households/{household}', [HouseholdController::class, 'update'])
            ->name('api.v1.households.update');

        Route::get('/households/{household}/members', [HouseholdMemberController::class, 'index'])
            ->name('api.v1.households.members.index');
        Route::patch('/households/{household}/members/{member}', [HouseholdMemberController::class, 'update'])
            ->name('api.v1.households.members.update');
        Route::delete('/households/{household}/members/{member}', [HouseholdMemberController::class, 'destroy'])
            ->name('api.v1.households.members.destroy');

        Route::get('/households/{household}/invitations', [HouseholdInvitationController::class, 'index'])
            ->name('api.v1.households.invitations.index');
        Route::post('/households/{household}/invitations', [HouseholdInvitationController::class, 'store'])
            ->name('api.v1.households.invitations.store');
        Route::delete('/households/{household}/invitations/{invitation}', [HouseholdInvitationController::class, 'destroy'])
            ->name('api.v1.households.invitations.destroy');

        Route::get('/households/{household}/expenses', [ExpenseController::class, 'index'])
            ->name('api.v1.households.expenses.index');
        Route::post('/households/{household}/expenses', [ExpenseController::class, 'store'])
            ->name('api.v1.households.expenses.store');
        Route::get('/households/{household}/expenses/{expense}', [ExpenseController::class, 'show'])
            ->name('api.v1.households.expenses.show');
        Route::patch('/households/{household}/expenses/{expense}', [ExpenseController::class, 'update'])
            ->name('api.v1.households.expenses.update');
        Route::delete('/households/{household}/expenses/{expense}', [ExpenseController::class, 'destroy'])
            ->name('api.v1.households.expenses.destroy');

        Route::get('/households/{household}/balances', BalanceController::class)
            ->name('api.v1.households.balances.show');
        Route::get('/households/{household}/settlements', [SettlementController::class, 'index'])
            ->name('api.v1.households.settlements.index');
        Route::post('/households/{household}/settlements', [SettlementController::class, 'store'])
            ->name('api.v1.households.settlements.store');
        Route::delete('/households/{household}/settlements/{settlement}', [SettlementController::class, 'destroy'])
            ->name('api.v1.households.settlements.destroy');

        Route::get('/households/{household}/chores', [ChoreController::class, 'index'])
            ->name('api.v1.households.chores.index');
        Route::post('/households/{household}/chores', [ChoreController::class, 'store'])
            ->name('api.v1.households.chores.store');
        Route::get('/households/{household}/chores/{chore}', [ChoreController::class, 'show'])
            ->name('api.v1.households.chores.show');
        Route::patch('/households/{household}/chores/{chore}', [ChoreController::class, 'update'])
            ->name('api.v1.households.chores.update');
        Route::post('/households/{household}/chores/{chore}/complete', [ChoreController::class, 'complete'])
            ->name('api.v1.households.chores.complete');
        Route::post('/households/{household}/chores/{chore}/reopen', [ChoreController::class, 'reopen'])
            ->name('api.v1.households.chores.reopen');
        Route::delete('/households/{household}/chores/{chore}', [ChoreController::class, 'destroy'])
            ->name('api.v1.households.chores.destroy');

        Route::get('/households/{household}/activity', ActivityController::class)
            ->name('api.v1.households.activity.index');

        Route::get('/households/{household}/shopping-lists', [ShoppingListController::class, 'index'])
            ->name('api.v1.households.shopping-lists.index');
        Route::post('/households/{household}/shopping-lists', [ShoppingListController::class, 'store'])
            ->name('api.v1.households.shopping-lists.store');
        Route::get('/households/{household}/shopping-lists/{shoppingList}', [ShoppingListController::class, 'show'])
            ->name('api.v1.households.shopping-lists.show');
        Route::patch('/households/{household}/shopping-lists/{shoppingList}', [ShoppingListController::class, 'update'])
            ->name('api.v1.households.shopping-lists.update');
        Route::delete('/households/{household}/shopping-lists/{shoppingList}', [ShoppingListController::class, 'destroy'])
            ->name('api.v1.households.shopping-lists.destroy');

        Route::post('/households/{household}/shopping-lists/{shoppingList}/items', [ShoppingItemController::class, 'store'])
            ->name('api.v1.households.shopping-lists.items.store');
        Route::patch('/households/{household}/shopping-lists/{shoppingList}/items/{item}', [ShoppingItemController::class, 'update'])
            ->name('api.v1.households.shopping-lists.items.update');
        Route::delete('/households/{household}/shopping-lists/{shoppingList}/items/{item}', [ShoppingItemController::class, 'destroy'])
            ->name('api.v1.households.shopping-lists.items.destroy');

        Route::get('/households/{household}/bills', [BillController::class, 'index'])
            ->name('api.v1.households.bills.index');
        Route::post('/households/{household}/bills', [BillController::class, 'store'])
            ->name('api.v1.households.bills.store');
        Route::get('/households/{household}/bills/{bill}', [BillController::class, 'show'])
            ->name('api.v1.households.bills.show');
        Route::patch('/households/{household}/bills/{bill}', [BillController::class, 'update'])
            ->name('api.v1.households.bills.update');
        Route::post('/households/{household}/bills/{bill}/pay', [BillController::class, 'pay'])
            ->name('api.v1.households.bills.pay');
        Route::post('/households/{household}/bills/{bill}/reopen', [BillController::class, 'reopen'])
            ->name('api.v1.households.bills.reopen');
        Route::delete('/households/{household}/bills/{bill}', [BillController::class, 'destroy'])
            ->name('api.v1.households.bills.destroy');
    });
});
