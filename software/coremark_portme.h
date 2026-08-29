#ifndef CORE_PORTME_H
#define CORE_PORTME_H

#define HAS_FLOAT 0
#define HAS_TIME_H 0
#define USE_CLOCK 0
#define HAS_STDIO 0
#define HAS_PRINTF 0
#define SEED_METHOD SEED_VOLATILE
#define MEM_METHOD MEM_STATIC
#define MULTITHREAD 1
#define MAIN_HAS_NOARGC 1
#define MAIN_HAS_NORETURN 0
#define COMPILER_VERSION "riscv64-linux-gnu-gcc"
#define COMPILER_FLAGS "-march=rv32i -mabi=ilp32 -O2"
#define MEM_LOCATION "STATIC"
#define PARALLEL_METHOD "none"

typedef signed short ee_s16;
typedef unsigned short ee_u16;
typedef signed int ee_s32;
typedef unsigned int ee_u32;
typedef unsigned char ee_u8;
typedef ee_u32 ee_ptr_int;
typedef ee_u32 ee_size_t;
typedef ee_u32 CORE_TICKS;
typedef ee_u32 CORETIMETYPE;
typedef ee_u32 secs_ret;

#define NULL ((void *)0)
#define align_mem(x) (void *)(4 + (((ee_ptr_int)(x)-1) & ~3))

typedef struct CORE_PORTABLE_S {
    ee_u8 portable_id;
} core_portable;

extern ee_u32 default_num_contexts;
void portable_init(core_portable *p, int *argc, char *argv[]);
void portable_fini(core_portable *p);
void start_time(void);
void stop_time(void);
CORE_TICKS get_time(void);
secs_ret time_in_secs(CORE_TICKS ticks);
int ee_printf(const char *fmt, ...);

#define PERFORMANCE_RUN 0
#define VALIDATION_RUN 1
#define PROFILE_RUN 0
#ifndef COREMARK_ITERATIONS
#define COREMARK_ITERATIONS 1
#endif
#define ITERATIONS COREMARK_ITERATIONS

#endif
