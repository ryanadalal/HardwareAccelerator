typedef unsigned int u32;

u32 __udivsi3(u32 dividend, u32 divisor)
{
    u32 quotient = 0;
    u32 remainder = 0;
    int bit;

    if (divisor == 0)
        return ~0u;

    for (bit = 31; bit >= 0; bit--) {
        remainder = (remainder << 1) | ((dividend >> bit) & 1u);
        if (remainder >= divisor) {
            remainder -= divisor;
            quotient |= 1u << bit;
        }
    }

    return quotient;
}

u32 __umodsi3(u32 dividend, u32 divisor)
{
    u32 remainder = 0;
    int bit;

    if (divisor == 0)
        return dividend;

    for (bit = 31; bit >= 0; bit--) {
        remainder = (remainder << 1) | ((dividend >> bit) & 1u);
        if (remainder >= divisor)
            remainder -= divisor;
    }

    return remainder;
}

int __divsi3(int dividend, int divisor)
{
    u32 magnitude_dividend;
    u32 magnitude_divisor;
    u32 quotient;
    int negative;

    if (divisor == 0)
        return -1;

    magnitude_dividend = dividend < 0 ? 0u - (u32)dividend : (u32)dividend;
    magnitude_divisor = divisor < 0 ? 0u - (u32)divisor : (u32)divisor;
    quotient = __udivsi3(magnitude_dividend, magnitude_divisor);
    negative = (dividend < 0) != (divisor < 0);

    return negative ? -(int)quotient : (int)quotient;
}

int __modsi3(int dividend, int divisor)
{
    u32 magnitude_dividend;
    u32 magnitude_divisor;
    u32 remainder;

    if (divisor == 0)
        return dividend;

    magnitude_dividend = dividend < 0 ? 0u - (u32)dividend : (u32)dividend;
    magnitude_divisor = divisor < 0 ? 0u - (u32)divisor : (u32)divisor;
    remainder = __umodsi3(magnitude_dividend, magnitude_divisor);

    return dividend < 0 ? -(int)remainder : (int)remainder;
}

int __mulsi3(int left, int right)
{
    u32 multiplicand = (u32)left;
    u32 multiplier = (u32)right;
    u32 product = 0;

    while (multiplier != 0) {
        if (multiplier & 1u)
            product += multiplicand;
        multiplicand <<= 1;
        multiplier >>= 1;
    }

    return (int)product;
}
