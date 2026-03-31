#ifndef IMU_STREAM_SERVICE_H
#define IMU_STREAM_SERVICE_H

#include <zephyr/bluetooth/conn.h>

int imu_stream_service_init(void);

void imu_stream_service_on_connected(struct bt_conn *conn);
void imu_stream_service_on_disconnected(void);

#endif
