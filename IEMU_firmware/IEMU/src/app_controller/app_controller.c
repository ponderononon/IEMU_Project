/*
 * app_controller.c
 *
 * Application policy layer.
 *
 * Responsibilities:
 *  - Own recording state machine
 *  - Decide when IMU starts/stops
 *  - Decide when storage session resets
 *  - Provide clean API for BLE layer
 *
 * It coordinates high-level behavior.
 */

#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <zephyr/drivers/gpio.h>
#include <inttypes.h>

#include "app_controller.h"
#include "../imu/imu_fifo/imu_fifo.h"
#include "../imu/imu_storage/imu_storage.h"

LOG_MODULE_REGISTER(app_controller, LOG_LEVEL_INF);


/* ============================================================
 *                      STATE MACHINE
 * ============================================================ */

/*
 * Current system states.
 *
 * For Mode (A):
 *   RECORDING implies streaming as well.
 */
typedef enum {
    APP_STATE_IDLE = 0,
    APP_STATE_RECORDING,
} app_state_t;

/* Private state variable */
static app_state_t app_state;

/* ============================================================
 *                      LED CONFIG
 * ============================================================ */

#define LED0_NODE DT_ALIAS(led0)

static const struct gpio_dt_spec led =
    GPIO_DT_SPEC_GET(LED0_NODE, gpios);

/* ============================================================
 *                      LED UPDATE
 * ============================================================ */

static void update_led(void)
{
    bool recording = (app_state == APP_STATE_RECORDING);
    gpio_pin_set_dt(&led, !recording);
}


/* ============================================================
 *                      INITIALIZATION
 * ============================================================ */

int app_controller_init(void)
{
    if (!gpio_is_ready_dt(&led)) {
        LOG_ERR("LED GPIO not ready");
        return -ENODEV;
    }

    int err = gpio_pin_configure_dt(&led, GPIO_OUTPUT_ACTIVE);
    if (err) {
        LOG_ERR("LED config failed (%d)", err);
        return err;
    }

    app_state = APP_STATE_IDLE;
    update_led();

    LOG_INF("App controller initialized");

    return 0;
}


/* ============================================================
 *                      START RECORDING
 * ============================================================ */

/*
 * Called by BLE control layer.
 *
 * Returns:
 *  0        → success
 * -EBUSY    → already recording
 * -EINVAL   → invalid state
 * <other>   → IMU or storage failure
 */
int app_controller_start(void)
{
    /* Already recording? */
    if (app_state == APP_STATE_RECORDING) {
        return -EBUSY;
    }

    /* Only valid transition: IDLE → RECORDING */
    if (app_state != APP_STATE_IDLE) {
        return -EINVAL;
    }

    /*
     * Reset storage session first.
     * This clears read/write pointers and statistics.
     */
    imu_storage_start_session();

    /*
     * Enable IMU FIFO sampling.
     * This activates interrupt-driven acquisition.
     */
    int err = imu_fifo_enable(true);
    if (err) {
        LOG_ERR("IMU enable failed: %d", err);
        return err;
    }

    /* Update state last, only after success */
    app_state = APP_STATE_RECORDING;
    update_led();

    LOG_INF("Recording started");

    return 0;
}


/* ============================================================
 *                      STOP RECORDING
 * ============================================================ */

/*
 * Called by BLE control layer.
 *
 * Returns:
 *  0        → success
 * -EINVAL   → not currently recording
 */
int app_controller_stop(void)
{
    /* Only valid transition: RECORDING → IDLE */
    if (app_state != APP_STATE_RECORDING) {
        return -EINVAL;
    }

    /*
     * Disable IMU sampling.
     * Storage will naturally drain remaining data.
     */
    imu_fifo_enable(false);

    app_state = APP_STATE_IDLE;
    update_led();

    uint64_t finalSampleCountFifo = imu_fifo_total_samples_get();
    LOG_INF("FIFO Samples emitted: %" PRIu64, finalSampleCountFifo);

    
    LOG_INF("Recording stopppped"); 

    k_msleep(200);
    
    uint32_t sampleCount = imu_recording_samples_count_get();
    LOG_INF("Samples streamed: %" PRIu32, sampleCount);
    
    return 0;
}


/* ============================================================
 *                      STATE QUERY
 * ============================================================ */

bool app_controller_is_recording(void)
{
    return (app_state == APP_STATE_RECORDING);
}


/* ============================================================
 *                      BLE DISCONNECT POLICY
 * ============================================================ */

/*
 * Called when BLE disconnects.
 *
 * For Mode (A) continuous streaming:
 *  - We continue recording.
 *  - Flash acts as buffer.
 *
 * If desired, policy could later stop recording here.
 */
void app_controller_on_ble_disconnected(void)
{
    LOG_INF("BLE disconnected");

    /*
     * In continuous mode we keep recording.
     *
     * possibly:
     * app_controller_stop();
     */
}


/* ============================================================
 *                      STORAGE OVERFLOW HOOK
 * ============================================================ */

/*
 * Optional future extension.
 *
 * Called by storage module when flash ring buffer
 * is about to overwrite unread data.
 *
 * For Mode (A):
 *   We allow overwrite-oldest.
 *
 * This function allows centralized policy changes later.
 */
void app_controller_on_storage_overflow(void)
{
    LOG_WRN("Storage overflow occurred");

    /*
     * Current policy:
     *   Allow overwrite.
     *
     * Alternative policies:
     *   - Stop recording
     *   - Raise error state
     *   - Notify BLE status
     */
}
