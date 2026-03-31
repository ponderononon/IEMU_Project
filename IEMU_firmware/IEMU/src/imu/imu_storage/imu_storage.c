#include "imu_storage.h"
#include "../imu_fifo/imu_fifo.h" 
#include "../imu_types.h"

#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <zephyr/storage/flash_map.h>
#include <zephyr/sys/byteorder.h>
#include <zephyr/sys/util.h>

LOG_MODULE_REGISTER(imu_storage, LOG_LEVEL_INF);

/* ============================================================
 *                      CONFIGURATION
 * ============================================================ */

#define RECORDS_PER_BATCH 25
#define WRITE_BUF_SIZE (RECORDS_PER_BATCH * sizeof(imu_sample_t))

/* ============================================================
 *                      MODULE STATE
 * ============================================================ */

/* Flash partition */
static const struct flash_area *imu_fa;
//static size_t write_offset;
//static size_t read_offset;   
static size_t write_pos; /* head */
static size_t read_pos; /* tail */
static size_t used_bytes; /* how many bytes currently stored*/
static u_int64_t dropped_records_overwrite;

K_MUTEX_DEFINE(flash_mutex);

#define IMU_FLAG_AG_PRESENT 0x0001

/* Write staging buffer */
static uint8_t write_buf[WRITE_BUF_SIZE];
static size_t write_buf_len;

/* Semaphore for FIFO → storage notification */
K_SEM_DEFINE(storage_sem, 0, 1);

static uint32_t stream_seq;  

static uint32_t recording_samples_count = 0;

/* Statistics */
static uint64_t total_records_written;

/* ============================================================
 *                      SAMPLE BATCH HEADER
 * ============================================================ */
typedef struct __packed {
    uint32_t seq;
    uint64_t first_ts_us;
    uint16_t sample_count;
    uint16_t flags;
} imu_ble_frame_hdr_t;

/* ============================================================
 *                      INTERNAL HELPERS
 * ============================================================ */

static void writer_reset(void)
{
    write_pos = 0;
    read_pos = 0;
    used_bytes = 0;
    write_buf_len = 0;

    recording_samples_count = 0;
    total_records_written = 0;
    stream_seq = 0;

    dropped_records_overwrite = 0;
}

/* ==== RING BUFFER TO RRAM ==== */
static inline bool writer_can_accept(void)
{
    return (write_buf_len + sizeof(imu_sample_t)) <= WRITE_BUF_SIZE;
}

static inline void writer_append(const imu_sample_t *rec)
{
    memcpy(&write_buf[write_buf_len], rec, sizeof(imu_sample_t));
    write_buf_len += sizeof(imu_sample_t);
}


/* ==== WRITE BUFFER TO RRAM ==== */
static size_t cap_bytes(void)
{
    return imu_fa ? imu_fa->fa_size : 0;
}

/* write bytes into circular RRAM at pos, wrapping if needed */
static int write_rram_wrap(size_t pos, const u_int8_t *src, size_t len)
{
    size_t cap = cap_bytes();
    if (!cap || len > cap) return -EINVAL;

    /* if it fits -> write the whole length (len) 
     * if it doesn't fit -> write only what fits (cap - pos)
     */
    size_t first = MIN(len, cap - pos);
    int err = flash_area_write(imu_fa, pos, src, first);
    if (err) return err;

    size_t rem = len - first;
    if (rem) {
        int err = flash_area_write(imu_fa, 0, src + first, rem);
        if (err) return err;
    }
    return 0;
}

/* read bytes from circular RRAM at pos, wrapping if needed */
static int read_rram_wrap(size_t pos, const u_int8_t *dst, size_t len)
{
    size_t cap = cap_bytes();
    if (!cap || len > cap) return -EINVAL;
    
    size_t first = MIN(len, cap - pos);
    int err = flash_area_read(imu_fa, pos, dst, first);
    if (err) return err;

    size_t rem = len - first;
    if (rem) {
        int err = flash_area_read(imu_fa, 0, dst + first, rem);
        if (err) return err;
    }
    return 0;
}

/* ============================================================
 *                      WRITE
 * ============================================================ */
static int writer_flush_to_rram(void)
{
    if (write_buf_len == 0) {
        return 0;
    }

    size_t cap = cap_bytes();
    if (!cap) return -EINVAL;

    /* If buffer chunk is bigger than the whole partition, impossible */
    if (write_buf_len > cap) {
        LOG_ERR("RRAM to small for write chunk len=%u cap%u",
        (u_int32_t)write_buf_len, (u_int32_t)cap);
        return -ENOSPC;
    }

    k_mutex_lock(&flash_mutex, K_FOREVER);

    /* Ensure enough free space; if not, drop oldest records until it fits */
    size_t free_bytes = cap - used_bytes;
    if (write_buf_len > free_bytes) {
        size_t need = write_buf_len - free_bytes;

        /* Drop whole imu_sample_t records
         * (need + sizeof(imu_sample_t) - 1) instead of just need, to round up with integers
         */
        size_t drop_recs = (need + sizeof(imu_sample_t) - 1) / sizeof(imu_sample_t);
        size_t drop_bytes = drop_recs * sizeof(imu_sample_t);

        /* shouldn't happen, but to be safe */
        if (drop_bytes > used_bytes) {
            drop_bytes = used_bytes; 
        }

        /* progressing the read buffer here is the "overwrite"
         * % cap wraps it back around if necessary
         */
        read_pos = (read_pos + drop_bytes) % cap;
        used_bytes -= drop_bytes;

        dropped_records_overwrite += drop_bytes / sizeof(imu_sample_t);

        LOG_WRN("RRAM overwrite: dropped %u recs to make room",
                (uint32_t)(drop_bytes / sizeof(imu_sample_t)));
    }

    /* there is enough space now, so write with wrap */
    int err = write_rram_wrap(write_pos, write_buf, write_buf_len);
    if (err) {
        k_mutex_unlock(&flash_mutex);

        LOG_ERR("RRAM write failed: pos=%u len=%u err=%d",
                (uint32_t)write_pos, (uint32_t)write_buf_len, err);
        return err;
    }

    /* advance the write position after successful write, % cap to wrap around if necessary */
    write_pos = (write_pos + write_buf_len) % cap;
    used_bytes += write_buf_len;

    total_records_written += write_buf_len / sizeof(imu_sample_t);

    write_buf_len = 0;

    k_mutex_unlock(&flash_mutex);
    return 0;
    
    
    /* -------- Partition boundary protection -------- */
    /*if (write_offset + write_buf_len > imu_fa->fa_size) {
        LOG_ERR("RRAM FULL");
        return -ENOSPC;
    }*/

    /* -------- Actual write -------- */
    /*
    int err = flash_area_write(imu_fa,
                              write_offset,
                              write_buf,
                              write_buf_len);
    k_mutex_unlock(&flash_mutex);                          

    if (err) {
        LOG_ERR("RRAM write failed: off=%u len=%u err=%d",
                (uint32_t)write_offset,
                (uint32_t)write_buf_len,
                err);
        return err;
    }

    total_records_written += write_buf_len / sizeof(imu_sample_t);

    write_offset += write_buf_len;
    write_buf_len = 0;

    return 0;
    */
}

/* ============================================================
 *                      READ
 * ============================================================ */
/* We give in a buffer (with length of it) and 
 * we then fill that buffer with a header and the amount of samples that still fit. 
 * We then return the filled buffer (out) */
static size_t read_from_rram_into_stage_frame(uint8_t *buf, size_t max_len, imu_storage_commit_t *tok)
{
    if (!imu_fa || !buf || !tok) return 0;

    const size_t hdr_len = sizeof(imu_ble_frame_hdr_t);
    const size_t stride  = 12; // ax ay az gx gy gz (6 * int16)

    if (max_len < hdr_len + stride) return 0;

    size_t cap = cap_bytes();

    k_mutex_lock(&flash_mutex, K_FOREVER);

    size_t avail_bytes = used_bytes;
    size_t avail_recs  = avail_bytes / sizeof(imu_sample_t);
    if (avail_recs == 0) {
        k_mutex_unlock(&flash_mutex);
        return 0; // not even one full record written
    }

    size_t max_samples = (max_len - hdr_len) / stride;
    if (max_samples > avail_recs) {
        max_samples = avail_recs;
    }

    /* type casting the incoming buffer into imu_ble_frame_hdr_t 
     * the buffer has eg 244 bytes and the first 16 bytes are now "reserved" as 
     */
    imu_ble_frame_hdr_t *hdr = (imu_ble_frame_hdr_t *)buf;
    size_t out = hdr_len;

    imu_sample_t s;
    uint16_t count = 0;
    uint64_t first_ts = 0;

    uint32_t seq = stream_seq;

    for (size_t i = 0; i < max_samples; i++) {
        size_t pos = (read_pos + i * sizeof(imu_sample_t)) % cap;

        int err = read_rram_wrap(pos, (u_int8_t *)&s, sizeof(s));
        if (err) {
            k_mutex_unlock(&flash_mutex);
            LOG_ERR("flash read failed pos=%u err=%d", (uint32_t)pos, err);
            return 0;
        }

        if (i == 0) first_ts = s.t_us;

        // pack accel+gyro, little-endian
        sys_put_le16((uint16_t)s.ax, &buf[out + 0]);
        sys_put_le16((uint16_t)s.ay, &buf[out + 2]);
        sys_put_le16((uint16_t)s.az, &buf[out + 4]);
        sys_put_le16((uint16_t)s.gx, &buf[out + 6]);
        sys_put_le16((uint16_t)s.gy, &buf[out + 8]);
        sys_put_le16((uint16_t)s.gz, &buf[out + 10]);

        out += stride;
        count++;
    }    

    // Fill header (LE on air)
    hdr->seq          = sys_cpu_to_le32(seq);
    hdr->first_ts_us  = sys_cpu_to_le64(first_ts);
    hdr->sample_count = sys_cpu_to_le16(count);
    hdr->flags        = sys_cpu_to_le16(IMU_FLAG_AG_PRESENT);

    /* fill token (for commit later) */
    tok->sample_count = count;
    tok->seq          = seq;
    tok->reserved     = 0;

    k_mutex_unlock(&flash_mutex);

    return out;
}

int imu_storage_commit_frame(const imu_storage_commit_t *tok)
{
    if (!imu_fa || !tok) return -EINVAL;

    size_t cap = cap_bytes();
    size_t consume_bytes = (size_t)tok->sample_count * sizeof(imu_sample_t);

    k_mutex_lock(&flash_mutex, K_FOREVER);

    /* sanity: don't consume more than we have */
    size_t avail_recs = used_bytes / sizeof(imu_sample_t);
    if (tok->sample_count == 0 || tok->sample_count > avail_recs) {
        k_mutex_unlock(&flash_mutex);
        return -EINVAL;
    }

    /* consume */
    read_pos = (read_pos + consume_bytes) % cap;
    used_bytes -= consume_bytes;

    /* count samples being sent out for debug */
    recording_samples_count += tok->sample_count;

    /* now advance seq exactly once per successfully-committed frame */
    stream_seq++;

    k_mutex_unlock(&flash_mutex);
    return 0;
}


/* ============================================================
 *                      STORAGE THREAD
 * ============================================================ */

static void imu_storage_thread(void *p1, void *p2, void *p3)
{
    ARG_UNUSED(p1);
    ARG_UNUSED(p2);
    ARG_UNUSED(p3);

    imu_sample_t sample;

    while (1) {

        /* Wait until FIFO signals data available...if there is no semaphore given, it will stop and wait for K_FOREVER not consuming any CPU */
        k_sem_take(&storage_sem, K_FOREVER);

        if (imu_fa == NULL) {
            LOG_INF("NO Flash available, storage thread was skipped");
            continue;
        }
        /* Drain ring buffer */
        while (1) {

            size_t got = imu_fifo_read((uint8_t *)&sample,
                                       sizeof(sample));

            if (got != sizeof(sample)) {
                break; /* no more data, exit this while loop and go back up to the k_sem_take */
            }

            /* if writer buffer is full, flush to RRAM */
            if (!writer_can_accept()) {
                writer_flush_to_rram();
            }

            /* append the sample to writer buffer */
            writer_append(&sample);
        }

        /* Flush any remaining partial batch */
        writer_flush_to_rram();
    }
}

K_THREAD_DEFINE(imu_storage_tid,
                2048,
                imu_storage_thread,
                NULL, NULL, NULL,
                4, 0, 0);


/* ============================================================
 *                      PUBLIC API
 * ============================================================ */

int imu_storage_init(const struct flash_area *fa)
{
    if (!fa)
        return -EINVAL;

    imu_fa = fa;

    writer_reset();

    LOG_INF("IMU storage initialized (size=%u)",
            imu_fa->fa_size);

    return 0;
}

void imu_storage_start_session(void)
{
    writer_reset();
}

void imu_storage_signal_data_ready(void)
{
    k_sem_give(&storage_sem);
}

size_t imu_storage_stage_frame(uint8_t *buf, size_t max_len, imu_storage_commit_t *tok) {
    return read_from_rram_into_stage_frame(buf, max_len, tok);
}

/*
size_t imu_storage_read_frame(uint8_t *buf, size_t max_len)
{
    return read_from_rram_into_stage_frame(buf, max_len);
}*/

/*
size_t imu_storage_write_offset_get(void) { return write_offset; }
uint64_t imu_storage_total_records_written_get(void) { return total_records_written; }*/
//size_t imu_storage_bytes_used_get(void) { return used_bytes; }
//uint64_t imu_storage_dropped_overwrite_get(void) { return dropped_records_overwrite; }
uint32_t imu_recording_samples_count_get(void) { 
    uint32_t v;
    k_mutex_lock(&flash_mutex, K_FOREVER);
    v = recording_samples_count;
    k_mutex_unlock(&flash_mutex);
    return v; 
} 

