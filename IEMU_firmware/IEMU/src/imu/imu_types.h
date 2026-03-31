#ifndef IMU_TYPES_H
#define IMU_TYPES_H

#include <stdint.h>

/*
 * IMU sample format.
 *
 * This is the canonical in-memory and on-flash layout.
 * Any change here is a protocol/storage change.
 */
typedef struct __packed {
    uint64_t t_us;    /* Timestamp in microseconds */
    int16_t ax;
    int16_t ay;
    int16_t az;
    int16_t gx;
    int16_t gy;
    int16_t gz;
} imu_sample_t;

/* Ensure layout stability */
BUILD_ASSERT(sizeof(imu_sample_t) == 20,
             "imu_sample_t must be 20 bytes");

#endif
