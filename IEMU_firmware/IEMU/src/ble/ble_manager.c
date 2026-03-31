#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>

#include <zephyr/bluetooth/bluetooth.h>
#include <zephyr/bluetooth/gap.h>
#include <zephyr/bluetooth/gatt.h>
#include <zephyr/bluetooth/conn.h>

#include "ble_manager.h"

LOG_MODULE_REGISTER(ble_manager, LOG_LEVEL_INF);

/* ============================================================
 *                      INTERNAL STATE
 * ============================================================ */

static struct bt_conn *current_conn;

static struct k_work adv_work;
static struct bt_gatt_exchange_params exchange_params;

/* ============================================================
 *                      ADVERTISING DATA
 * ============================================================ */

#define DEVICE_NAME CONFIG_BT_DEVICE_NAME
#define DEVICE_NAME_LEN (sizeof(DEVICE_NAME) - 1)
static const uint8_t mfg_data[] = { 0x42, 0x4F, 0x55, 0x4E, 0x43, 0x45 }; // "BOUNCE"

static const struct bt_le_adv_param *adv_param =
    BT_LE_ADV_PARAM(
        BT_LE_ADV_OPT_CONN | BT_LE_ADV_OPT_USE_IDENTITY,
        BT_GAP_ADV_FAST_INT_MIN_1,
        BT_GAP_ADV_FAST_INT_MAX_1,
        NULL
    );

static const struct bt_data ad[] = {
    BT_DATA_BYTES(BT_DATA_FLAGS,
                  BT_LE_AD_GENERAL | BT_LE_AD_NO_BREDR),
    BT_DATA_BYTES(BT_DATA_UUID128_ALL,
        BT_UUID_128_ENCODE(0x12345678,0x1234,0x1234,0x1234,0x1234567890ab)),
    BT_DATA(BT_DATA_MANUFACTURER_DATA, mfg_data, sizeof(mfg_data)),
};

static const struct bt_data sd[] = {
    BT_DATA(BT_DATA_NAME_COMPLETE,
            DEVICE_NAME,
            DEVICE_NAME_LEN),
};

/* ============================================================
 *                      INTERNAL HELPERS
 * ============================================================ */

static void exchange_func(struct bt_conn *conn,
                          uint8_t att_err,
                          struct bt_gatt_exchange_params *params)
{
    if (!att_err) {
        uint16_t mtu = bt_gatt_get_mtu(conn) - 3;
        LOG_INF("MTU updated: %u bytes", mtu);
    } else {
        LOG_WRN("MTU exchange failed (%u)", att_err);
    }
}

static void update_phy(struct bt_conn *conn)
{
    const struct bt_conn_le_phy_param phy = {
        .options = BT_CONN_LE_PHY_OPT_NONE,
        .pref_rx_phy = BT_GAP_LE_PHY_2M,
        .pref_tx_phy = BT_GAP_LE_PHY_2M,
    };

    int err = bt_conn_le_phy_update(conn, &phy);
    if (err) {
        LOG_WRN("PHY update failed (%d)", err);
    }
}

static void update_data_length(struct bt_conn *conn)
{
    struct bt_conn_le_data_len_param len = {
        .tx_max_len  = BT_GAP_DATA_LEN_MAX,
        .tx_max_time = BT_GAP_DATA_TIME_MAX,
    };

    int err = bt_conn_le_data_len_update(conn, &len);
    if (err) {
        LOG_WRN("Data length update failed (%d)", err);
    }
}

static void update_mtu(struct bt_conn *conn)
{
    exchange_params.func = exchange_func;

    int err = bt_gatt_exchange_mtu(conn, &exchange_params);
    if (err) {
        LOG_WRN("MTU exchange failed (%d)", err);
    }
}

/* ============================================================
 *                      CONNECTION CALLBACKS
 * ============================================================ */

static void connected(struct bt_conn *conn, uint8_t err)
{
    if (err) {
        LOG_ERR("Connection failed (%u)", err);
        return;
    }

    LOG_INF("Connected");

    current_conn = bt_conn_ref(conn);

    update_phy(conn);
    update_data_length(conn);
    update_mtu(conn);
}

static void disconnected(struct bt_conn *conn, uint8_t reason)
{
    LOG_INF("Disconnected (reason %u)", reason);

    if (current_conn) {
        bt_conn_unref(current_conn);
        current_conn = NULL;
    }

    k_work_submit(&adv_work);
}

void on_le_param_updated(struct bt_conn *conn, uint16_t interval, uint16_t latency, uint16_t timeout)
{
    double connection_interval = interval*1.25;         // in ms
    uint16_t supervision_timeout = timeout*10;          // in ms
    LOG_INF("Connection parameters updated: interval %.2f ms, latency %d intervals, timeout %d ms", connection_interval, latency, supervision_timeout);
}

void on_le_phy_updated(struct bt_conn *conn, struct bt_conn_le_phy_info *param)
{
    // PHY Updated
    if (param->tx_phy == BT_CONN_LE_TX_POWER_PHY_1M) {
        LOG_INF("PHY updated. New PHY: 1M");
    }
    else if (param->tx_phy == BT_CONN_LE_TX_POWER_PHY_2M) {
        LOG_INF("PHY updated. New PHY: 2M");
    }
    else if (param->tx_phy == BT_CONN_LE_TX_POWER_PHY_CODED_S8) {
        LOG_INF("PHY updated. New PHY: Long Range");
    }
}

void on_le_data_len_updated(struct bt_conn *conn, struct bt_conn_le_data_len_info *info)
{
    uint16_t tx_len     = info->tx_max_len; 
    uint16_t tx_time    = info->tx_max_time;
    uint16_t rx_len     = info->rx_max_len;
    uint16_t rx_time    = info->rx_max_time;
    LOG_INF("Data length updated. Length %d/%d bytes, time %d/%d us", tx_len, rx_len, tx_time, rx_time);
}

static struct bt_conn_cb conn_callbacks = {
    .connected = connected,
    .disconnected = disconnected,
    .le_param_updated = on_le_param_updated,
    .le_phy_updated = on_le_phy_updated,
    .le_data_len_updated = on_le_data_len_updated,
};

/* ============================================================
 *                      ADVERTISING
 * ============================================================ */

static void adv_work_handler(struct k_work *work)
{
    int err = bt_le_adv_start(adv_param,
                              ad, ARRAY_SIZE(ad),
                              sd, ARRAY_SIZE(sd));

    if (err) {
        LOG_ERR("Advertising failed (%d)", err);
    } else {
        LOG_INF("Advertising started");
    }
}

/* ============================================================
 *                      PUBLIC API
 * ============================================================ */

int ble_manager_init(void)
{
    int err;

    k_work_init(&adv_work, adv_work_handler);

    err = bt_enable(NULL);
    if (err) {
        LOG_ERR("Bluetooth init failed (%d)", err);
        return err;
    }

    bt_conn_cb_register(&conn_callbacks);

    LOG_INF("Bluetooth initialized");

    return 0;
}

int ble_manager_start_advertising(void)
{
    k_work_submit(&adv_work);
    return 0;
}

struct bt_conn *ble_manager_get_connection(void)
{
    return current_conn;
}
