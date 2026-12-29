<?php

use App\Jobs\DispatchBillRemindersJob;
use App\Services\BillReminderService;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Artisan::command('bills:send-reminders', function (BillReminderService $reminderService): void {
    $count = $reminderService->dispatchDueReminders();
    $this->info("Dispatched {$count} bill reminder(s).");
})->purpose('Dispatch due-date reminders for upcoming and overdue household bills');

Schedule::job(new DispatchBillRemindersJob)
    ->dailyAt('09:00')
    ->withoutOverlapping();
