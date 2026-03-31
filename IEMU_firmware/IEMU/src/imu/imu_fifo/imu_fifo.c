/* imu_fifo.c */

#include "imu_fifo.h"

#include <zephyr/kernel.h>
#include <zephyr/device.h>
#include <zephyr/drivers/i2c.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/logging/log.h>
#include <zephyr/sys/ring_buffer.h>

#include "../imu_types.h"
#include "../imu_storage/imu_storage.h"
#include "lsm6dsl_reg.h"

LOG_MODULE_REGISTER(imu_fifo, LOG_LEVEL_DBG);

/* ============================================================
 *                      DEVICETREE
 * ============================================================ */
#define IMU_NODE DT_NODELABEL(lsm6dsl)

/* I2C specification pulled from devicetree */
static const struct i2c_dt_spec imu_i2c = I2C_DT_SPEC_GET(IMU_NODE);

/* Interrupt pin from devicetree: irq-gpios = <&gpio0 2 GPIO_ACTIVE_HIGH>; */
static const struct gpio_dt_spec imu_int = GPIO_DT_SPEC_GET(IMU_NODE, irq_gpios);

/* ============================================================
 *                      RING BUFFER
 * ============================================================ */

#define IMU_RB_SIZE 16384

RING_BUF_DECLARE(imu_rb, IMU_RB_SIZE);

/* ============================================================
 *                      ST IMU DRIVER CONTEXT
 * ============================================================ */

/*
* These two functions are the "glue" between:
*   - ST's generic driver (lsm6dsl_reg.c)
*   - Zephyr's I2C API
*
* The ST IMU driver will call these whenever it needs
* to read or write a register.
*/

static int32_t platform_write(void *handle,
                              uint8_t reg,
                              const uint8_t *bufp,
                              uint16_t len)
{
    const struct i2c_dt_spec *bus =
        (const struct i2c_dt_spec *)handle;

    int rc = i2c_burst_write_dt(bus, reg, bufp, len);
    return (rc == 0) ? 0 : -1;
}

static int32_t platform_read(void *handle,
                             uint8_t reg,
                             uint8_t *bufp,
                             uint16_t len)
{
    const struct i2c_dt_spec *bus =
        (const struct i2c_dt_spec *)handle;

    int rc = i2c_burst_read_dt(bus, reg, bufp, len);
    return (rc == 0) ? 0 : -1;
}

/*
* ST driver context:
*  - function pointers for read/write
*  - handle = pointer to I2C bus description
*/
static stmdev_ctx_t dev_ctx = {
    .write_reg = platform_write,
    .read_reg  = platform_read,
    .mdelay    = NULL,
    .handle    = (void *)&imu_i2c,
};

/* ============================================================
 *                      FWD Declaration
 * ============================================================ */
static void imu_fifo_read_status(uint16_t *words,
                                 bool *waterm,
                                 bool *overrun,
                                 bool *empty,
                                 bool *full_smart);

static void imu_fifo_log_status(const char *tag);

static void imu_fifo_dump_regs(const char *tag);

static uint64_t total_samples;

/* ============================================================
 *                      FIFO CONFIGURATION
 * ============================================================ */

static int imu_fifo_configure_accel_gyro(void)
{
    uint8_t whoami = 0;
    uint8_t rst = 0;

    if (!device_is_ready(imu_i2c.bus)) {
        LOG_ERR("I2C bus not ready");
        return -ENODEV;
    }

    /* Verify device ID */
    lsm6dsl_device_id_get(&dev_ctx, &whoami);
    if (whoami != LSM6DSL_ID) {
        LOG_ERR("WHOAMI mismatch: 0x%02x", whoami);
        return -EIO;
    }

    /* Reset device */
    lsm6dsl_reset_set(&dev_ctx, PROPERTY_ENABLE);
    do {
        lsm6dsl_reset_get(&dev_ctx, &rst);
    } while (rst);

    /* Enable block data update */
    lsm6dsl_block_data_update_set(&dev_ctx, PROPERTY_ENABLE);

    /* Accelerometer and Gyro full scale: ±16g + 2000dps */
    lsm6dsl_xl_full_scale_set(&dev_ctx, LSM6DSL_16g);
    lsm6dsl_gy_full_scale_set(&dev_ctx, LSM6DSL_2000dps);

    /* Accelerometer and Gyro ODR */
    //lsm6dsl_xl_data_rate_set(&dev_ctx, LSM6DSL_XL_ODR_1k66Hz);
    lsm6dsl_xl_data_rate_set(&dev_ctx, LSM6DSL_XL_ODR_OFF);
    lsm6dsl_gy_data_rate_set(&dev_ctx, LSM6DSL_GY_ODR_OFF);

    /* FIFO batching: accel + gyro, no decimation */
    lsm6dsl_fifo_xl_batch_set(&dev_ctx, LSM6DSL_FIFO_XL_NO_DEC);
    lsm6dsl_fifo_gy_batch_set(&dev_ctx, LSM6DSL_FIFO_GY_NO_DEC);
    /*
     * FIFO watermark:
     * Each accel sample = 3 words (X,Y,Z)
     */
    lsm6dsl_fifo_watermark_set(&dev_ctx, 768); // 128 accel + gyro samples @ 1.6kHz ≈ 80 ms

    /* FIFO clock rate */
    //lsm6dsl_fifo_data_rate_set(&dev_ctx, LSM6DSL_FIFO_1k66Hz);
    lsm6dsl_fifo_data_rate_set(&dev_ctx, LSM6DSL_FIFO_DISABLE);

    /* FIFO stream (continuous) mode */
    //lsm6dsl_fifo_mode_set(&dev_ctx, LSM6DSL_STREAM_MODE);
    lsm6dsl_fifo_mode_set(&dev_ctx, LSM6DSL_BYPASS_MODE);

    /*
     * FIFO watermark interrupt to INT1 pin.
     */
    lsm6dsl_int1_route_t int1 = {0};
    lsm6dsl_pin_int1_route_get(&dev_ctx, &int1);
    int1.int1_fth = 1; /* FIFO threshold (watermark) */
    lsm6dsl_pin_int1_route_set(&dev_ctx, int1);

    LOG_INF("LSM6DSL FIFO accel-only configured (watermark interrupt on INT1)");
    imu_fifo_dump_regs("after_config");

    return 0;
}

/* ============================================================
 *          FIFO START/STOP HELPERS
 * ============================================================ */

static int imu_hw_start(void)
{
    int rc;

    /*
     * FIFO into BYPASS first to flush/clear any old samples and
     * (most importantly) allow INT line to deassert before we arm GPIO IRQ.
     */
    rc = lsm6dsl_fifo_mode_set(&dev_ctx, LSM6DSL_BYPASS_MODE);
    if (rc) {
        LOG_ERR("fifo_mode_set(BYPASS) failed: %d", rc);
        return -EIO;
    }
    k_sleep(K_MSEC(2));

    /*
     * Enable sensor ODR(s).
     * Accel
     */
    rc = lsm6dsl_xl_data_rate_set(&dev_ctx, LSM6DSL_XL_ODR_1k66Hz);
    if (rc) {
        LOG_ERR("xl_data_rate_set failed: %d", rc);
        return -EIO;
    }

    /* Gyro */
    rc = lsm6dsl_gy_data_rate_set(&dev_ctx, LSM6DSL_GY_ODR_1k66Hz);
    if (rc) { 
        LOG_ERR("gy_data_rate_set failed: %d", rc); 
        return -EIO; 
    }
     
    /*
     * Start FIFO clock + streaming mode.
     */
    rc = lsm6dsl_fifo_data_rate_set(&dev_ctx, LSM6DSL_FIFO_1k66Hz);
    if (rc) {
        LOG_ERR("fifo_data_rate_set failed: %d", rc);
        return -EIO;
    }

    rc = lsm6dsl_fifo_mode_set(&dev_ctx, LSM6DSL_STREAM_MODE);
    if (rc) {
        LOG_ERR("fifo_mode_set(STREAM) failed: %d", rc);
        return -EIO;
    }

    total_samples = 0;

    imu_fifo_log_status("after_start");
    imu_fifo_dump_regs("after_start");

    return 0;
}

static int imu_hw_stop(void)
{
    int rc;

    /*
     * FIFO stops first, then ODR stops.
     * This prevents the FIFO continuing to fill while "disabled".
     */
    rc = lsm6dsl_fifo_mode_set(&dev_ctx, LSM6DSL_BYPASS_MODE);
    if (rc) {
        LOG_ERR("fifo_mode_set(BYPASS) failed: %d", rc);
        return -EIO;
    }

    rc = lsm6dsl_fifo_data_rate_set(&dev_ctx, LSM6DSL_FIFO_DISABLE);
    if (rc) {
        LOG_ERR("fifo_data_rate_set(DISABLE) failed: %d", rc);
        return -EIO;
    }

    rc = lsm6dsl_xl_data_rate_set(&dev_ctx, LSM6DSL_XL_ODR_OFF);
    if (rc) {
        LOG_ERR("xl_data_rate_set(OFF) failed: %d", rc);
        return -EIO;
    }

    rc = lsm6dsl_gy_data_rate_set(&dev_ctx, LSM6DSL_GY_ODR_OFF);
    if (rc) { 
        LOG_ERR("gy_data_rate_set(OFF) failed: %d", rc);
        return -EIO; 
    }
     

    imu_fifo_log_status("after_stop");
    imu_fifo_dump_regs("after_stop");

    return 0;
}


/* ============================================================
 *                      HELPER TYPE
 * ============================================================ */

/* 3-axis raw sample (X, Y, Z) */
typedef union {
    int16_t i16[3];
    uint8_t u8[6];
} axis3bit16_t;

/* ============================================================
 *                      INTERRUPT + WORKQUEUE OBJECTS 
 * ============================================================ */
/*
 * gpio_callback: Zephyr object that connects a pin interrupt to our ISR function.
 * k_work: a deferred job that runs in thread context (safe for I2C + logging).
 */
static struct gpio_callback imu_int_cb;
static struct k_work imu_fifo_work;

/*
 * Prevents scheduling work multiple times before it runs.
 * This avoids "interrupt storms" if FIFO stays above watermark while we drain.
 */
static atomic_t work_pending;

/* variable used for de/activating imu */
static atomic_t imu_enabled;


/* ============================================================
 *                      TIMESTAMP
 * ============================================================ */
static inline uint64_t now_us(void)
{
    return k_ticks_to_us_floor64(k_uptime_ticks());
}

struct imu_ts_state {
    uint32_t odr_hz;      /* 1660 */
    uint32_t rem;         /* remainder accumulator */
    uint64_t last_us;     /* last assigned timestamp */
};

static struct imu_ts_state ts = {
    .odr_hz = 1660,
    .rem = 0,
    .last_us = 0,
};

static inline uint32_t imu_ts_step_us(struct imu_ts_state *s)
{
    s->rem += 1000000U;
    uint32_t dt = s->rem / s->odr_hz;
    s->rem = s->rem % s->odr_hz;
    return dt;  /* dt is either 602 or 603 µs */
}
/* ! timestamping is currently still based on a set ODR, but should be backfed with the actual measured ODR ! */
/* ============================================================
 *                      FIFO DRAIN TO RING BUFFER
 * ============================================================ */
static uint64_t total_samples = 0;
static uint64_t dropped_samples = 0;
static uint32_t dbg_every = 0;

#define FIFO_CHUNK_BYTES  240  // keep smallish to stay quick; tune later

static uint8_t fifo_buf[FIFO_CHUNK_BYTES];

static void imu_fifo_drain_accel_gyro_to_rb(void)
{
    uint16_t words = 0;
    lsm6dsl_fifo_data_level_get(&dev_ctx, &words);

    // words are 16-bit words; 1 word = 2 bytes
    uint32_t bytes_avail = (uint32_t)words * 2U;

    // We expect accel+gyro = 12 bytes per "combined" sample
    // (6 accel + 6 gyro). Only consume full records.
    uint32_t bytes_to_read = bytes_avail;
    if (bytes_to_read > FIFO_CHUNK_BYTES) {
        bytes_to_read = FIFO_CHUNK_BYTES;
    }
    bytes_to_read = (bytes_to_read / 12U) * 12U;

    if (bytes_to_read == 0) {
        return;
    }

    // One burst read instead of 2 reads per sample
    lsm6dsl_fifo_raw_data_get(&dev_ctx, fifo_buf, bytes_to_read);

    // Timestamping
    uint32_t n = bytes_to_read / 12U;

    uint64_t t_end = now_us();
    if (ts.last_us && t_end <= ts.last_us) {
        t_end = ts.last_us + 1;
    }

    struct imu_ts_state local = ts;
    uint64_t span = 0;
    for (uint32_t i = 0; i < n - 1; i++) {
        span += imu_ts_step_us(&local);
    }
    uint64_t t = t_end - span;
    local = ts;

    bool wrote_any = false;

    for (uint32_t i = 0; i < n; i++) {
        uint8_t *p = &fifo_buf[i * 12U];

        // FIFO bytes are little-endian
        int16_t ax = (int16_t)(p[0] | (p[1] << 8));
        int16_t ay = (int16_t)(p[2] | (p[3] << 8));
        int16_t az = (int16_t)(p[4] | (p[5] << 8));
        int16_t gx = (int16_t)(p[6] | (p[7] << 8));
        int16_t gy = (int16_t)(p[8] | (p[9] << 8));
        int16_t gz = (int16_t)(p[10] | (p[11] << 8));

        imu_sample_t s = {
            .t_us = t,
            .ax = ax, .ay = ay, .az = az,
            .gx = gx, .gy = gy, .gz = gz,
        };

        uint32_t wrote = ring_buf_put(&imu_rb, (uint8_t *)&s, sizeof(s));
        total_samples++;

        if (wrote == sizeof(s)) {
            wrote_any = true;
        } else {
            dropped_samples++;
        }

        dbg_every++;
        if ((dbg_every % 50) == 0) {
            LOG_INF("IMU health: total=%llu dropped_rb=%llu rb_used=%u/%u",
                    total_samples,
                    dropped_samples,
                    imu_fifo_ringbuf_used_get(),
                    imu_fifo_ringbuf_capacity_get());

            imu_fifo_log_status("periodic");
        }

        if (i + 1 < n) {
            t += imu_ts_step_us(&local);
        }
    }

    if (wrote_any) {
        imu_storage_signal_data_ready();
    }

    ts = local;
    ts.last_us = t;

    uint16_t words_after = 0;
    lsm6dsl_fifo_data_level_get(&dev_ctx, &words_after);

    if (words_after > 0 && words_after >= 768) { // >= watermark ...should factor the 768 into a variable out
        LOG_WRN("IMU FIFO still above watermark after drain: words=%u", words_after);
        imu_fifo_log_status("after_drain");
    }
}

/* ============================================================
 *                      WORK HANDLER
 * ============================================================ */
static void imu_fifo_work_handler(struct k_work *work)
{
    ARG_UNUSED(work);

    // Drain multiple chunks in one work invocation, but cap it.
    for (int iter = 0; iter < 8; iter++) {
        imu_fifo_drain_accel_gyro_to_rb();

        int level = gpio_pin_get_dt(&imu_int);
        if (level == 0) {
            break; // below watermark -> INT low
        }
    }

    atomic_clear(&work_pending);

    if (atomic_get(&imu_enabled)) {
        gpio_pin_interrupt_configure_dt(&imu_int, GPIO_INT_EDGE_TO_ACTIVE);
    }
}


/* ============================================================
 *                      GPIO ISR
 * ============================================================ */
static void imu_gpio_isr(const struct device *dev,
                         struct gpio_callback *cb,
                         uint32_t pins)
{
    ARG_UNUSED(dev);
    ARG_UNUSED(cb);
    ARG_UNUSED(pins);

    if (!atomic_get(&imu_enabled)) {
        return;
    }

    static uint32_t isr_count;

    isr_count++;
    if ((isr_count % 50) == 0) {
        LOG_INF("IMU: ISR fired %u times", isr_count);
    }

    /* If work already scheduled, do nothing. */
    if (atomic_cas(&work_pending, 0, 1)) {
        /*
         * Disables interrupt while work is pending.
         * This prevents repeated firing while FIFO stays above watermark.
         */
        (void)gpio_pin_interrupt_configure_dt(&imu_int, GPIO_INT_DISABLE);

        k_work_submit(&imu_fifo_work);
    }
}

/* ===================================
 *              PUBLIC APIs
 * =================================== */

/* ============================================================
 *                      INIT
 * ============================================================ */

int imu_fifo_init(void)
{
    int rc;

    /* Configure FIFO + IMU interrupt routing */
    rc = imu_fifo_configure_accel_gyro();
    if (rc) {
        LOG_ERR("IMU FIFO configure failed: %d", rc);
        return rc;
    }

    /* Configure GPIO interrupt pin */
    if (!device_is_ready(imu_int.port)) {
        LOG_ERR("IMU interrupt GPIO controller not ready");
        return -ENODEV;
    }
    
    /* Initialize the deferred work item */
    k_work_init(&imu_fifo_work, imu_fifo_work_handler);
    atomic_clear(&work_pending);
    atomic_clear(&imu_enabled);

    rc = gpio_pin_configure_dt(&imu_int, GPIO_INPUT);
    if (rc) {
        LOG_ERR("gpio_pin_configure_dt failed: %d", rc);
        return rc;
    }

    /* Hook up callback */
    /* When GPIO interrupt happens call imu_gpio_isr */
    /* BIT(imu_int.pin) means Pin 2 */
    gpio_init_callback(&imu_int_cb, imu_gpio_isr, BIT(imu_int.pin));
    rc = gpio_add_callback(imu_int.port, &imu_int_cb);
    if (rc) {
        LOG_ERR("gpio_add_callback failed: %d", rc);
        return rc;
    }

    LOG_INF("IMU FIFO interrupt-driven mode initialized (GPIO0.%d)", imu_int.pin);

    return 0;
}

/* ============================================================
 *                      ENABLE / DISABLE
 * ============================================================ */

int imu_fifo_enable(bool enable)
{
    int rc;

    if (enable) {
        /* Reset timestamp state */
        ts.rem = 0;
        ts.last_us = 0;

        /* Clear scheduling state */
        atomic_clear(&work_pending);
        atomic_set(&imu_enabled, 1);

        /*
         * IMPORTANT: IMU itself needs to start/flush FIFO BEFORE arming GPIO IRQ.
         * This ensures INT is low initially, so we don't miss the edge.
         */
        rc = imu_hw_start();
        if (rc) {
            LOG_ERR("IMU hw start failed: %d", rc);
            atomic_clear(&imu_enabled);
            return rc;
        }

        /*
         * Now the GPIO interrupt is armed (edge to active).
         * After flush, INT should be low and will raise on next watermark.
         */
        rc = gpio_pin_interrupt_configure_dt(&imu_int, GPIO_INT_EDGE_TO_ACTIVE);
        if (rc) {
            LOG_ERR("gpio_pin_interrupt_configure_dt failed: %d", rc);

            /* Trying to stop the IMU to avoid it running without IRQ */
            (void)imu_hw_stop();
            atomic_clear(&imu_enabled);
            return rc;
        }

        int level = gpio_pin_get_dt(&imu_int);
        LOG_INF("IMU FIFO enabled (INT level now=%d)", level);

        /*
         * Optional: if INT is still high (rare), kicking one drain once.
         * This should normally NOT be needed if flush works correctly
         */
        if (level > 0) {
            LOG_WRN("INT still high after start; kick drain once");
            if (atomic_cas(&work_pending, 0, 1)) {
                k_work_submit(&imu_fifo_work);
            }
        }

    } else {
        /*
         * Disable GPIO interrupt first (stop new scheduling),
         * then stop the IMU FIFO/ODR.
         */
        atomic_clear(&imu_enabled);

        (void)gpio_pin_interrupt_configure_dt(&imu_int, GPIO_INT_DISABLE);

        rc = imu_hw_stop();
        if (rc) {
            LOG_ERR("IMU hw stop failed: %d", rc);
            return rc;
        }

        LOG_INF("IMU FIFO disabled");
    }

    return 0;
}
/* ============================================================
 *                      FIFO READ
 * ============================================================ */
size_t imu_fifo_read(uint8_t *dst, size_t max_len)
{
    return ring_buf_get(&imu_rb, dst, max_len);
}

/* ============================================================
 *                      DEBUG STATS
 * ============================================================ */
uint64_t imu_fifo_total_samples_get(void) { return total_samples; }
uint64_t imu_fifo_dropped_samples_get(void) { return dropped_samples; }

uint32_t imu_fifo_ringbuf_capacity_get(void)
{
    return ring_buf_capacity_get(&imu_rb);
}

uint32_t imu_fifo_ringbuf_used_get(void)
{
    uint32_t cap = ring_buf_capacity_get(&imu_rb);
    uint32_t free = ring_buf_space_get(&imu_rb);
    return cap - free;
}

/* ============================================================
 *                      FIFO STATUS (DEBUG)
 * ============================================================ */
static void imu_fifo_read_status(uint16_t *words,
                                 bool *waterm,
                                 bool *overrun,
                                 bool *empty,
                                 bool *full_smart)
{
    lsm6dsl_fifo_status1_t s1 = {0};
    lsm6dsl_fifo_status2_t s2 = {0};

    /* Read raw status regs */
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_FIFO_STATUS1, (uint8_t *)&s1, 1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_FIFO_STATUS2, (uint8_t *)&s2, 1);

    /* diff_fifo is 11-bit: STATUS2.diff_fifo[2:0] as MSBs, STATUS1.diff_fifo as LSBs */
    if (words) {
        *words = ((uint16_t)s2.diff_fifo << 8) | (uint16_t)s1.diff_fifo;
    }

    if (waterm)     *waterm     = (s2.waterm != 0);
    if (overrun)    *overrun    = (s2.over_run != 0);
    if (empty)      *empty      = (s2.fifo_empty != 0);
    if (full_smart) *full_smart = (s2.fifo_full_smart != 0);
}

static void imu_fifo_log_status(const char *tag)
{
    uint16_t words = 0;
    bool waterm = false, overrun = false, empty = false, full_smart = false;

    imu_fifo_read_status(&words, &waterm, &overrun, &empty, &full_smart);

    if (overrun) {
        LOG_WRN("FIFO status(%s): words=%u waterm=%d overrun=%d empty=%d full_smart=%d",
                tag, words, waterm, overrun, empty, full_smart);
    } else {
        LOG_DBG("FIFO status(%s): words=%u waterm=%d overrun=%d empty=%d full_smart=%d",
                tag, words, waterm, overrun, empty, full_smart);
    }
}

/* ============================================================
 *                 FIFO / INT REGISTER READBACK
 * ============================================================ */

static void imu_fifo_dump_regs(const char *tag)
{
    uint8_t ctrl1 = 0, ctrl2 = 0, ctrl3 = 0, ctrl4 = 0, ctrl5 = 0;
    uint8_t int1  = 0, int2  = 0, md1   = 0, md2   = 0;

    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_FIFO_CTRL1, &ctrl1, 1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_FIFO_CTRL2, &ctrl2, 1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_FIFO_CTRL3, &ctrl3, 1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_FIFO_CTRL4, &ctrl4, 1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_FIFO_CTRL5, &ctrl5, 1);

    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_INT1_CTRL, &int1, 1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_INT2_CTRL, &int2, 1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_MD1_CFG,   &md1,  1);
    (void)lsm6dsl_read_reg(&dev_ctx, LSM6DSL_MD2_CFG,   &md2,  1);

    /* Watermark is 11-bit: FIFO_CTRL2[2:0] are MSBs, FIFO_CTRL1[7:0] LSBs */
    uint16_t fth = ((uint16_t)(ctrl2 & 0x07U) << 8) | (uint16_t)ctrl1;

    /* FIFO_CTRL5: [2:0]=mode, [6:3]=odr_fifo */
    uint8_t fifo_mode = (ctrl5 & 0x07U);
    uint8_t odr_fifo  = (ctrl5 >> 3) & 0x0FU;

    /* FIFO_CTRL3: decimations */
    uint8_t dec_xl =  (ctrl3 & 0x07U);
    uint8_t dec_g  = (ctrl3 >> 3) & 0x07U;

    /* INT1_CTRL bits */
    bool int1_drdy_xl = (int1 & BIT(0)) != 0;
    bool int1_drdy_g  = (int1 & BIT(1)) != 0;
    bool int1_fth     = (int1 & BIT(3)) != 0;
    bool int1_ovr     = (int1 & BIT(4)) != 0;
    bool int1_full    = (int1 & BIT(5)) != 0;

    LOG_INF("IMU dump(%s): FTH=%u (CTRL1=0x%02x CTRL2=0x%02x) "
            "FIFO: CTRL5=0x%02x mode=%u odr=%u | CTRL3=0x%02x xl_dec=%u g_dec=%u "
            "INT1_CTRL=0x%02x [fth=%d ovr=%d full=%d drdy_xl=%d drdy_g=%d] "
            "INT2_CTRL=0x%02x MD1=0x%02x MD2=0x%02x",
            tag,
            fth, ctrl1, ctrl2,
            ctrl5, fifo_mode, odr_fifo,
            ctrl3, dec_xl, dec_g,
            int1, int1_fth, int1_ovr, int1_full, int1_drdy_xl, int1_drdy_g,
            int2, md1, md2);
}
