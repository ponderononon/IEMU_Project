/*
 * imu_debug.c
 *
 * Optional low-priority debug monitor for IMU pipeline.
 *
 * - Runs in its own low-priority thread
 * - Periodically prints FIFO + storage statistics
 * - Completely removed from build if CONFIG_IMU_DEBUG=n
 */

#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>

#include "../imu_fifo/imu_fifo.h"
#include "../imu_storage/imu_storage.h"
#include "imu_debug.h"


LOG_MODULE_REGISTER(imu_debug, LOG_LEVEL_INF);

/* ============================================================
 *                      CONFIGURATION
 * ============================================================ */

/* Stack + priority for debug thread */
#define IMU_DEBUG_STACK_SIZE   1024
#define IMU_DEBUG_PRIORITY     10   /* Lower priority than FIFO/storage */

/* Default log interval */
#define IMU_DEBUG_PERIOD_MS    1000

/* IMU ODR (for expected sample estimation) */
#define IMU_ODR_HZ             1660

/* ============================================================
 *                      MODULE STATE
 * ============================================================ */

static atomic_t dbg_enabled;
static uint32_t dbg_period_ms = IMU_DEBUG_PERIOD_MS;

static uint64_t start_us;

/* ============================================================
 *                      INTERNAL HELPERS
 * ============================================================ */

static inline uint64_t now_us(void)
{
    return k_ticks_to_us_floor64(k_uptime_ticks());
}

/* ============================================================
 *                      DEBUG THREAD
 * ============================================================ */

static void imu_debug_thread(void *a, void *b, void *c)
{
    ARG_UNUSED(a);
    ARG_UNUSED(b);
    ARG_UNUSED(c);

    while (1) {

        if (atomic_get(&dbg_enabled)) {

            uint64_t elapsed_us = now_us() - start_us;

            uint64_t expected_samples =
                (elapsed_us * IMU_ODR_HZ) / 1000000ULL;

            uint64_t total_samples =
                imu_fifo_total_samples_get();

            uint64_t dropped_samples =
                imu_fifo_dropped_samples_get();

            uint32_t rb_used =
                imu_fifo_ringbuf_used_get();

            uint32_t rb_capacity =
                imu_fifo_ringbuf_capacity_get();

            /*size_t write_offset =
                imu_storage_write_offset_get();

            uint64_t total_written =
                imu_storage_total_records_written_get();*/

            LOG_INF("IMU DBG | exp=%llu total=%llu drop=%llu rb=%u/%u",
                   /* (uint32_t)write_offset,
                    total_written,*/
                    expected_samples,
                    total_samples,
                    dropped_samples,
                    rb_used,
                    rb_capacity);
        }

        k_sleep(K_MSEC(dbg_period_ms));
    }
}

/* Dedicated low-priority thread */
K_THREAD_DEFINE(imu_debug_tid,
                IMU_DEBUG_STACK_SIZE,
                imu_debug_thread,
                NULL, NULL, NULL,
                IMU_DEBUG_PRIORITY,
                0, 0);

/* ============================================================
 *                      PUBLIC API
 * ============================================================ */

int imu_debug_init(void)
{
    atomic_clear(&dbg_enabled);
    return 0;
}

void imu_debug_start(uint32_t period_ms)
{
    if (period_ms > 0) {
        dbg_period_ms = period_ms;
    }

    start_us = now_us();
    atomic_set(&dbg_enabled, 1);

    LOG_INF("IMU debug started (%u ms)", dbg_period_ms);
}

void imu_debug_stop(void)
{
    atomic_clear(&dbg_enabled);
    LOG_INF("IMU debug stopped");
}
/*

int imu_debug_init(void) { return 0; }
void imu_debug_start(uint32_t period_ms) { ARG_UNUSED(period_ms); }
void imu_debug_stop(void) {}

*/