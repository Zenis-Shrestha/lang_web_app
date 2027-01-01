<?php

namespace App\Enums;

use BenSampo\Enum\Enum;

/**
 * @method static static OptionOne()
 * @method static static OptionTwo()
 * @method static static OptionThree()
 */
final class LicStatus extends Enum
{
    const No = false;
    const Yes = true;
    const Unknown = null;
    //added Unknown option to handle cases where the license status is not determined or not provided. (this was after sql injection issue solved on VAPT )
}
