<?php

namespace App\Providers;

use App\Models\Bill;
use App\Models\Chore;
use App\Models\Expense;
use App\Models\Household;
use App\Models\Settlement;
use App\Models\ShoppingList;
use App\Policies\BillPolicy;
use App\Policies\ChorePolicy;
use App\Policies\ExpensePolicy;
use App\Policies\HouseholdPolicy;
use App\Policies\SettlementPolicy;
use App\Policies\ShoppingListPolicy;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        Gate::policy(Household::class, HouseholdPolicy::class);
        Gate::policy(Expense::class, ExpensePolicy::class);
        Gate::policy(Settlement::class, SettlementPolicy::class);
        Gate::policy(Chore::class, ChorePolicy::class);
        Gate::policy(ShoppingList::class, ShoppingListPolicy::class);
        Gate::policy(Bill::class, BillPolicy::class);

        RateLimiter::for('api', static function (Request $request): Limit {
            $key = $request->user()?->getAuthIdentifier() ?? $request->ip();

            return Limit::perMinute(120)->by((string) $key);
        });
    }
}
