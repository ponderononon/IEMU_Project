/*
 * imu_stream_service.c
 *
 * BLE GATT service for continuous IMU streaming.
 *
 * Responsibilities:
 *  - Define IMU Stream Service (GATT)
 *  - Handle control commands from central
 *  - Stream framed IMU data via notifications
 *  - Expose status notifications
 *
 * This module does NOT:
 *  - Access IMU registers
 *  - Access flash directly
 *  - Manage recording policy
 *
 * It is purely a transport + protocol layer.
 */

#include <zephyr/kernel.h>
#include <zephyr/bluetooth/bluetooth.h>
#include <zephyr/bluetooth/gatt.h>
#include <zephyr/logging/log.h>

#include "imu_stream_service.h"
#include "../app_controller/app_controller.h"
#include "../imu/imu_storage/imu_storage.h"

LOG_MODULE_REGISTER(imu_stream_service, LOG_LEVEL_INF);

/* ============================================================
 *                      UUID DEFINITIONS
 * ============================================================ */

/*
 * Base UUID:
 * 12345678-1234-5678-1234-56789abcdef0
 *
 * We vary the last byte for characteristics.
 */

#define BT_UUID_IMU_STREAM_SERVICE \
    BT_UUID_DECLARE_128( \
        BT_UUID_128_ENCODE(0x12345678, 0x1234, 0x5678, 0x1234, 0x56789abcdef0))

#define BT_UUID_IMU_STREAM_CONTROL \
    BT_UUID_DECLARE_128( \
        BT_UUID_128_ENCODE(0x12345678, 0x1234, 0x5678, 0x1234, 0x56789abcdef1))

#define BT_UUID_IMU_STREAM_CONTROL_RSP \
    BT_UUID_DECLARE_128( \
        BT_UUID_128_ENCODE(0x12345678, 0x1234, 0x5678, 0x1234, 0x56789abcdef2))

#define BT_UUID_IMU_STREAM_DATA \
    BT_UUID_DECLARE_128( \
        BT_UUID_128_ENCODE(0x12345678, 0x1234, 0x5678, 0x1234, 0x56789abcdef3))

#define BT_UUID_IMU_STREAM_STATUS \
    BT_UUID_DECLARE_128( \
        BT_UUID_128_ENCODE(0x12345678, 0x1234, 0x5678, 0x1234, 0x56789abcdef4))

/* ============================================================
 *                      COMMAND DEFINITIONS
 * ============================================================ */

#define IMU_CMD_START_STREAM   0x01
#define IMU_CMD_STOP_STREAM    0x02

typedef struct __packed {
    uint8_t  command;
    uint8_t  reserved;
    uint16_t param;
} imu_ctrl_cmd_t;

/* ============================================================
 *                      RESPONSE DEFINITIONS
 * ============================================================ */

#define IMU_RESULT_OK              0x00
#define IMU_RESULT_ERROR_BUSY      0x01
#define IMU_RESULT_INVALID_STATE   0x02
#define IMU_RESULT_INTERNAL_ERROR  0x03

typedef struct __packed {
    uint8_t  command;  // Which command is being answered
    uint8_t  result;   // Success / failure
    uint16_t detail;   // Extra info (optional)
} imu_ctrl_rsp_t;

/* ============================================================
 *                      STREAM FRAME HEADER
 * ============================================================ */

typedef struct __packed {
    uint32_t seq;
    uint32_t first_ts_us;
    uint16_t sample_count;
    uint16_t reserved;
} imu_frame_header_t;

/* ============================================================
 *                      FORWARD DECLARATIONS
 * ============================================================ */
 /* GATT handlers */
static ssize_t control_write(struct bt_conn *conn,
                             const struct bt_gatt_attr *attr,
                             const void *buf,
                             uint16_t len,
                             uint16_t offset,
                             uint8_t flags);


static void control_rsp_ccc_changed(const struct bt_gatt_attr *attr,
                                    uint16_t value);

static void data_ccc_changed(const struct bt_gatt_attr *attr,
                             uint16_t value);

static void status_ccc_changed(const struct bt_gatt_attr *attr,
                               uint16_t value);

/* Internal helpers */
static int send_control_response(uint8_t cmd, uint8_t result);
static void send_status_update(void);
/* ============================================================
 *                      STATIC STATE
 * ============================================================ */

static struct bt_conn *current_conn;

static struct bt_gatt_indicate_params ctrl_ind_params;
static bool control_indication_in_progress;
static imu_ctrl_rsp_t ctrl_rsp_buffer;

static bool data_ccc_enabled;
static bool stream_running;
static bool status_notify_enabled;

/* Semaphore used to wake streaming thread */
K_SEM_DEFINE(stream_sem, 0, 1);

/* Frame sequence counter */
static uint32_t frame_seq;

/* For handling stop indication*/
static struct k_work_delayable stop_ind_work;
static atomic_t stop_ind_pending;
static uint8_t stop_ind_tries;
static uint8_t stop_ind_result;

/* ============================================================
 *                      GATT SERVICE DEFINITION
 * ============================================================ */
#define CONTROL_RSP_VALUE_INDEX 4
#define DATA_VALUE_INDEX        7
#define STATUS_VALUE_INDEX      10

BT_GATT_SERVICE_DEFINE(
    imu_stream_svc,

    BT_GATT_PRIMARY_SERVICE(BT_UUID_IMU_STREAM_SERVICE), // [0]

    /* Control Write Characteristic */
    BT_GATT_CHARACTERISTIC(                                 // [1] decl
        BT_UUID_IMU_STREAM_CONTROL,                         // [2] value
        BT_GATT_CHRC_WRITE | BT_GATT_CHRC_WRITE_WITHOUT_RESP,
        BT_GATT_PERM_WRITE,
        NULL,
        control_write,
        NULL),
    
    /* Control Response Characteristic */
    BT_GATT_CHARACTERISTIC(                                 // [3] decl
        BT_UUID_IMU_STREAM_CONTROL_RSP,                     // [4] value
        BT_GATT_CHRC_INDICATE,
        BT_GATT_PERM_NONE,
        NULL,
        NULL,
        NULL),

    BT_GATT_CCC(control_rsp_ccc_changed,                     // [5]
            BT_GATT_PERM_READ | BT_GATT_PERM_WRITE),

    /* Data Characteristic */
    BT_GATT_CHARACTERISTIC(                                  // [6] decl
        BT_UUID_IMU_STREAM_DATA,                             // [7] value
        BT_GATT_CHRC_NOTIFY,
        BT_GATT_PERM_NONE,
        NULL,
        NULL,
        NULL),

    BT_GATT_CCC(data_ccc_changed,                            // [8]
                BT_GATT_PERM_READ | BT_GATT_PERM_WRITE),

    /* Status Characteristic */
    BT_GATT_CHARACTERISTIC(                                  // [9] decl
        BT_UUID_IMU_STREAM_STATUS,                           // [10] value
        BT_GATT_CHRC_NOTIFY,    
        BT_GATT_PERM_NONE,
        NULL,
        NULL,
        NULL),

    BT_GATT_CCC(status_ccc_changed,                         // [11]
                BT_GATT_PERM_READ | BT_GATT_PERM_WRITE),
);

/* ============================================================
 *                      CONTROL WRITE HANDLER
 * ============================================================ */

/* callback to prevent busy error, when indicate is still on its way*/
static void control_indicate_cb(struct bt_conn *conn,
                                struct bt_gatt_indicate_params *params,
                                uint8_t err)
{
    if (err) {
        LOG_WRN("Control indication failed: %u", err);
    } else {
        LOG_DBG("Control indication acknowledged");
    }

    control_indication_in_progress = false;
}

static int send_control_response(uint8_t cmd,
                                 uint8_t result)
{
    if (!current_conn)
        return -ENOTCONN;
    
    if (control_indication_in_progress)
        return -EBUSY;

    ctrl_rsp_buffer.command = cmd;
    ctrl_rsp_buffer.result  = result;
    ctrl_rsp_buffer.detail  = 0;

    ctrl_ind_params.attr = &imu_stream_svc.attrs[CONTROL_RSP_VALUE_INDEX];
    ctrl_ind_params.func = control_indicate_cb;
    ctrl_ind_params.data = &ctrl_rsp_buffer;
    ctrl_ind_params.len  = sizeof(ctrl_rsp_buffer);

    /* >>> INSERT DEBUG CHECK HERE <<< */
        bool sub = bt_gatt_is_subscribed(current_conn,
                                        &imu_stream_svc.attrs[CONTROL_RSP_VALUE_INDEX],
                                        BT_GATT_CCC_INDICATE);

        LOG_ERR("ControlRsp subscribed on this conn? %d", sub);
        /* >>> END DEBUG CHECK <<< */

    int err = bt_gatt_indicate(current_conn, &ctrl_ind_params);
    if (err) {
        LOG_ERR("bt_gatt_indicate failed: %d", err);
    } else {
        control_indication_in_progress = true;
    }

    return err;
}

/* ============================================================
 *                      CONTROL WRITE HANDLER
 * ============================================================ */

static ssize_t control_write(struct bt_conn *conn,
                             const struct bt_gatt_attr *attr,
                             const void *buf,
                             uint16_t len,
                             uint16_t offset,
                             uint8_t flags)
{
    if (len < sizeof(imu_ctrl_cmd_t)) {
        return BT_GATT_ERR(BT_ATT_ERR_INVALID_ATTRIBUTE_LEN);
    }

    if (current_conn != conn) {
        if (current_conn) {
            bt_conn_unref(current_conn);
        }
        current_conn = bt_conn_ref(conn);
    }

    const imu_ctrl_cmd_t *cmd = buf;

    switch (cmd->command) {

    case IMU_CMD_START_STREAM:
        LOG_INF("IMU strehahm start command");

        int err = app_controller_start();
        uint8_t result;

        if (err == 0) {
            result = IMU_RESULT_OK;
            stream_running = true;
            if (data_ccc_enabled) {
                k_sem_give(&stream_sem);
            }
        } else if (err == -EBUSY) {
            result = IMU_RESULT_ERROR_BUSY;
        } else if (err == -EINVAL) {
            result = IMU_RESULT_INVALID_STATE;
        } else {
            result = IMU_RESULT_INTERNAL_ERROR;
        }

        int rsp_err_start = send_control_response(IMU_CMD_START_STREAM, result);
        if (rsp_err_start) {
            LOG_WRN("Control response indicate failed: %d", rsp_err_start);
        } 

        break;

    case IMU_CMD_STOP_STREAM:
        LOG_INF("IMU stream stop command");

        // Stop streaming immediately so we don't keep filling TX buffers
        stream_running = false;

        // schedule the STOP indication once (avoid spamming)
        stop_ind_result = IMU_RESULT_OK;
        if (atomic_cas(&stop_ind_pending, 0, 1)) {
            stop_ind_tries = 0;
            // give the stack time to drain queued notifications
            k_work_schedule(&stop_ind_work, K_MSEC(50));
        }

        // Now stop hardware/recording
        app_controller_stop();
        break;

    default:
        LOG_WRN("Unknown IMU command: %u", cmd->command);
        break;
    }

    return len;
}

/* === for delayed stop indication, avoiding the imu notify busyness === */
static void stop_ind_work_fn(struct k_work *work)
{
    ARG_UNUSED(work);

    if (!current_conn) {
        atomic_clear(&stop_ind_pending);
        return;
    }

    int err = send_control_response(IMU_CMD_STOP_STREAM, stop_ind_result);

    if (err == 0) {
        // queued successfully; indicate cb will clear in_progress later
        atomic_clear(&stop_ind_pending);
        stop_ind_tries = 0;
        return;
    }

    // -ENOMEM/-EAGAIN => try again later
    if ((err == -ENOMEM || err == -EAGAIN) && stop_ind_tries++ < 10) {
        k_work_schedule(&stop_ind_work, K_MSEC(30));
        return;
    }

    // give up
    atomic_clear(&stop_ind_pending);
    stop_ind_tries = 0;
    LOG_WRN("STOP indication give up, err=%d", err);
}

/* ============================================================
 *                      CCC CALLBACKS
 * ============================================================ */

static void control_rsp_ccc_changed(const struct bt_gatt_attr *attr,
                                    uint16_t value)
{
    LOG_INF("Control RSP CCC changed: 0x%04x", value);

    /* Be robust: CCC is a bitmask */
    //control_indicate_enabled = (value & BT_GATT_CCC_INDICATE) != 0;

    /* Optional: if you want to accept notify too (some stacks…) */
    /* control_indicate_enabled = (value & (BT_GATT_CCC_INDICATE | BT_GATT_CCC_NOTIFY)) != 0; */
}


static void data_ccc_changed(const struct bt_gatt_attr *attr,
                             uint16_t value)
{
    data_ccc_enabled = (value & BT_GATT_CCC_NOTIFY) != 0;

    LOG_INF("Data CCC: %s", data_ccc_enabled ? "enabled" : "disabled");

     // If CCC just got enabled and we're already supposed to stream, wake thread
    if (data_ccc_enabled && stream_running) {
        k_sem_give(&stream_sem);
    }
}

static void status_ccc_changed(const struct bt_gatt_attr *attr,
                               uint16_t value)
{
    status_notify_enabled = (value == BT_GATT_CCC_NOTIFY);
}

/* ============================================================
 *                      STATUS NOTIFY
 * ============================================================ */

typedef struct __packed {
    uint8_t  recording;
    uint8_t  streaming;
    uint16_t dropped_samples;
} imu_status_t;

static void send_status_update(void)
{
    if (!status_notify_enabled || current_conn == NULL) {
        return;
    }

    imu_status_t status = {
        .recording = app_controller_is_recording(),
        .streaming = stream_running,
        .dropped_samples = imu_storage_get_dropped_count(),
    };

    bt_gatt_notify(current_conn,
                   &imu_stream_svc.attrs[STATUS_VALUE_INDEX],
                   &status,
                   sizeof(status));
}

/* ============================================================
 *                      STREAMING THREAD
 * ============================================================ */

#define STREAM_THREAD_STACK_SIZE 2048
#define STREAM_THREAD_PRIORITY   5

static void stream_thread(void *p1, void *p2, void *p3)
{
    /* needed to be able to use K_THREAD_DEFINE*/
    ARG_UNUSED(p1);
    ARG_UNUSED(p2);
    ARG_UNUSED(p3);

    /* Buffer sized for maximum MTU payload */
    uint8_t frame_buf[244];

    while (1) {

        /* Wait until streaming should begin */
        k_sem_take(&stream_sem, K_FOREVER);

        while (data_ccc_enabled &&
               stream_running &&
               current_conn &&
               app_controller_is_recording()) {

            imu_storage_commit_t tok;
            size_t payload_len;

            payload_len = imu_storage_stage_frame(frame_buf, sizeof(frame_buf), &tok);

            if (payload_len > 0) {

                int err = bt_gatt_notify(current_conn,
                                         &imu_stream_svc.attrs[DATA_VALUE_INDEX],
                                         frame_buf,
                                         payload_len);

                if (err == 0) {
                    (void)imu_storage_commit_frame(&tok);
                } else {
                    LOG_WRN("Notify failed: %d", err);
                    k_sleep(K_MSEC(5));
                }

            } else {
                /* No data ready yet */
                k_sleep(K_MSEC(1));
            }
        }
        frame_seq = 0;
    }
}

K_THREAD_DEFINE(imu_stream_thread_id,
                STREAM_THREAD_STACK_SIZE,
                stream_thread,
                NULL, NULL, NULL,
                STREAM_THREAD_PRIORITY,
                0, 0);

/* ============================================================
 *                      CONNECTION HOOKS
 * ============================================================ */

void imu_stream_service_on_connected(struct bt_conn *conn)
{
    current_conn = bt_conn_ref(conn);
}

void imu_stream_service_on_disconnected(void)
{
    if (current_conn) {
        bt_conn_unref(current_conn);
        current_conn = NULL;
    }

    control_indication_in_progress = false;

    stream_running = false;
    status_notify_enabled = false;
}

/* ============================================================
 *                      INIT
 * ============================================================ */

int imu_stream_service_init(void)
{
    frame_seq = 0;
    k_work_init_delayable(&stop_ind_work, stop_ind_work_fn);
    atomic_clear(&stop_ind_pending);
    stop_ind_tries = 0;
    return 0;
}
