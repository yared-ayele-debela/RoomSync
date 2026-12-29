<?php

namespace Database\Seeders;

use App\Enums\BillRecurrenceRule;
use App\Enums\HouseholdRole;
use App\Enums\RecurrenceRule;
use App\Enums\SplitType;
use App\Models\HouseholdMember;
use App\Models\User;
use App\Services\BillService;
use App\Services\ChoreService;
use App\Services\ExpenseService;
use App\Services\HouseholdService;
use App\Services\SettlementService;
use App\Services\ShoppingService;
use Illuminate\Database\Seeder;
use RuntimeException;

class DemoDataSeeder extends Seeder
{
    public function run(): void
    {
        if (app()->isProduction()) {
            throw new RuntimeException('DemoDataSeeder must not run in production.');
        }

        if (User::where('email', 'alice@roomsync.local')->exists()) {
            return;
        }

        $alice = User::create([
            'name' => 'Alice Rivera',
            'email' => 'alice@roomsync.local',
            'password' => 'Password123!',
        ]);
        $bob = User::create([
            'name' => 'Bob Chen',
            'email' => 'bob@roomsync.local',
            'password' => 'Password123!',
        ]);
        $carol = User::create([
            'name' => 'Carol Patel',
            'email' => 'carol@roomsync.local',
            'password' => 'Password123!',
        ]);

        $household = app(HouseholdService::class)->createHousehold(
            creator: $alice,
            name: 'Maple Street Apt 4B',
            currencyCode: 'USD',
        );

        foreach ([$bob, $carol] as $member) {
            HouseholdMember::create([
                'household_id' => $household->id,
                'user_id' => $member->id,
                'role' => HouseholdRole::Member,
                'joined_at' => now(),
            ]);
        }

        $expenseService = app(ExpenseService::class);
        $expenseService->createExpense($household, $alice, [
            'paid_by_user_id' => $alice->id,
            'title' => 'Weekly Groceries',
            'category' => 'groceries',
            'amount_cents' => 9000,
            'split_type' => SplitType::Equal,
            'expense_date' => now()->subDays(2)->toDateString(),
            'splits' => [
                ['user_id' => $alice->id],
                ['user_id' => $bob->id],
                ['user_id' => $carol->id],
            ],
        ]);

        $expenseService->createExpense($household, $bob, [
            'paid_by_user_id' => $bob->id,
            'title' => 'Electricity & Gas',
            'category' => 'utilities',
            'amount_cents' => 12000,
            'split_type' => SplitType::Percentage,
            'expense_date' => now()->subDay()->toDateString(),
            'splits' => [
                ['user_id' => $alice->id, 'percentage_bps' => 4000],
                ['user_id' => $bob->id, 'percentage_bps' => 3000],
                ['user_id' => $carol->id, 'percentage_bps' => 3000],
            ],
        ]);

        app(SettlementService::class)->recordSettlement($household, $carol, [
            'payer_user_id' => $carol->id,
            'payee_user_id' => $alice->id,
            'amount_cents' => 1000,
            'note' => 'Partial cash payment',
        ]);

        $choreService = app(ChoreService::class);
        $choreService->createChore($household, $alice, [
            'title' => 'Take out recycling & trash',
            'assigned_to_user_id' => $bob->id,
            'due_date' => now()->addDays(2)->toDateString(),
            'recurrence_rule' => RecurrenceRule::Weekly,
            'recurrence_interval' => 1,
        ]);
        $choreService->createChore($household, $alice, [
            'title' => 'Deep clean kitchen',
            'assigned_to_user_id' => $carol->id,
            'due_date' => now()->subDay()->toDateString(),
            'recurrence_rule' => RecurrenceRule::Biweekly,
            'recurrence_interval' => 1,
        ]);

        $shoppingService = app(ShoppingService::class);
        $list = $shoppingService->createList($household, $alice, 'Weekend Groceries');
        $shoppingService->addItem($household, $list, $alice, [
            'name' => 'Oat Milk',
            'quantity' => '2 cartons',
        ]);
        $shoppingService->addItem($household, $list, $bob, [
            'name' => 'Dish Soap',
            'quantity' => '1 bottle',
        ]);

        $billService = app(BillService::class);
        $billService->createBill($household, $alice, [
            'title' => 'Fiber Internet',
            'vendor' => 'MetroFiber',
            'amount_cents' => 6500,
            'due_date' => now()->addDays(2)->toDateString(),
            'assigned_to_user_id' => $bob->id,
            'recurrence_rule' => BillRecurrenceRule::Monthly,
            'recurrence_interval' => 1,
            'remind_days_before' => 3,
        ]);
        $billService->createBill($household, $alice, [
            'title' => 'Apartment Rent',
            'vendor' => 'Maple Property Mgmt',
            'amount_cents' => 240000,
            'due_date' => now()->addDays(12)->toDateString(),
            'assigned_to_user_id' => $alice->id,
            'recurrence_rule' => BillRecurrenceRule::Monthly,
            'recurrence_interval' => 1,
            'remind_days_before' => 5,
        ]);
    }
}
