#ifndef BLE_MANAGER_H
#define BLE_MANAGER_H

#include <zephyr/bluetooth/conn.h>

int ble_manager_init(void);
int ble_manager_start_advertising(void);
struct bt_conn *ble_manager_get_connection(void);

#endif