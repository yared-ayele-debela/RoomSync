<?php

namespace App\Enums;

enum RecurrenceRule: string
{
    case None = 'none';
    case Daily = 'daily';
    case Weekly = 'weekly';
    case Biweekly = 'biweekly';
    case Monthly = 'monthly';
}
