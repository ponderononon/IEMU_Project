#ifndef IMU_DEBUG_H
#define IMU_DEBUG_H

#include <stdint.h>

int imu_debug_init(void);
void imu_debug_start(uint32_t period_ms);
void imu_debug_stop(void);

#endif