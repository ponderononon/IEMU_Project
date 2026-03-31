#ifndef IMU_STORAGE_H
#define IMU_STORAGE_H

#pragma once

#include <zephyr/storage/flash_map.h>
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

typedef struct {
    uint16_t sample_count;   /* how many imu_sample_t were packed */
    uint16_t reserved;
    uint32_t seq;            /* optional: the seq used in header */
} imu_storage_commit_t;

size_t imu_storage_stage_frame(uint8_t *buf, size_t max_len, imu_storage_commit_t *tok);
int    imu_storage_commit_frame(const imu_storage_commit_t *tok);

int imu_storage_init(const struct flash_area *fa);
void imu_storage_start_session(void);
void imu_storage_signal_data_ready(void);
//size_t imu_storage_read_frame(uint8_t *buf, size_t max_len);

/* Stats (debug calls these) */
uint32_t imu_recording_samples_count_get(void); //<-here
/*
size_t   imu_storage_write_offset_get(void);
uint64_t imu_storage_total_records_written_get(void);
*/
#endif