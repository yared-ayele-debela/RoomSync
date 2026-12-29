<?php

namespace App\Jobs;

use App\Services\BillReminderService;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Queue\Queueable;

class DispatchBillRemindersJob implements ShouldQueue
{
    use Queueable;

    public function handle(BillReminderService $reminderService): void
    {
        $reminderService->dispatchDueReminders();
    }
}
