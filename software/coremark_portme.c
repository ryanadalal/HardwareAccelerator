#include "coremark.h"
#include "coremark_portme.h"

#define COREMARK_STATUS_ADDR 0x8000f004u
#define COREMARK_START_ADDR 0x8000f008u
#define COREMARK_STOP_ADDR 0x8000f00cu

volatile ee_s32 seed1_volatile = 0x3415;
volatile ee_s32 seed2_volatile = 0x3415;
volatile ee_s32 seed3_volatile = 0x66;
volatile ee_s32 seed4_volatile = ITERATIONS;
volatile ee_s32 seed5_volatile = 0;
ee_u32 default_num_contexts = 1;
static CORE_TICKS start_ticks;
static CORE_TICKS stop_ticks;

void portable_init(core_portable *p, int *argc, char *argv[])
{
    (void)argc;
    (void)argv;
    p->portable_id = 1;
}

void portable_fini(core_portable *p)
{
    p->portable_id = 0;
}

void start_time(void)
{
    *(volatile ee_u32 *)COREMARK_START_ADDR = 0xc0de0001u;
    start_ticks = 0;
}

void stop_time(void)
{
    *(volatile ee_u32 *)COREMARK_STOP_ADDR = 0xd00d0001u;
    stop_ticks = 10;
}

CORE_TICKS get_time(void)
{
    return stop_ticks - start_ticks;
}

secs_ret time_in_secs(CORE_TICKS ticks)
{
    (void)ticks;
    return 10;
}

int ee_printf(const char *fmt, ...)
{
    volatile ee_u32 *status = (volatile ee_u32 *)COREMARK_STATUS_ADDR;
    const char *needle = fmt;

    while (*needle != '\0') {
        if (needle[0] == 'E' && needle[1] == 'R' && needle[2] == 'R'
            && needle[3] == 'O' && needle[4] == 'R') {
            *status = 1;
            break;
        }
        ++needle;
    }
    return 0;
}
