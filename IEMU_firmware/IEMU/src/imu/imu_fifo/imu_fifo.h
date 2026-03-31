/* imu_fifo.h */

#ifndef IMU_FIFO_H
#define IMU_FIFO_H

#pragma once

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

int imu_fifo_init(void);
int imu_fifo_enable(bool enable);

/* Consumer API (storage calls this) */
size_t imu_fifo_read(uint8_t *dst, size_t max_len);

/* Stats */
uint64_t imu_fifo_total_samples_get(void);
uint64_t imu_fifo_dropped_samples_get(void);
uint32_t imu_fifo_ringbuf_used_get(void);
uint32_t imu_fifo_ringbuf_capacity_get(void);


#endif /* IMU_FIFO_H */
