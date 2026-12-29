<?php

namespace App\Enums;

enum SplitType: string
{
    case Equal = 'equal';
    case Custom = 'custom';
    case Percentage = 'percentage';
}
