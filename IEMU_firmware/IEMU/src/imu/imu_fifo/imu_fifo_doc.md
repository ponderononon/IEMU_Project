### IMU FIFO → Storage Flow Summary
#### High-Level Overview

1. imu_fifo_enable(true)
    - Enables GPIO interrupt.
    - Sets imu_enabled = 1.
    - IMU is already sampling internally.

2. IMU Sampling
    - LSM6DSL runs at configured ODR (e.g., 1660 Hz).
    - Samples accumulate in the hardware FIFO.
    - When watermark is reached, INT1 goes HIGH.

3. GPIO Interrupt (ISR)
    - Checks imu_enabled.
    - Disables GPIO interrupt (storm protection).
    - Submits imu_fifo_work.

4. Work Handler (Thread Context)
    - Calls imu_fifo_drain_accel_to_rb().
    - Reads FIFO samples.
    - Reconstructs timestamps.
    - Pushes samples into ring buffer.

5. Storage Notification
    - If at least one sample was written:
    - imu_storage_signal_data_ready() is called.
    - Storage thread wakes via semaphore.

6. Storage Thread
    - Drains ring buffer using imu_fifo_read().
    - Batches records.
    - Writes to flash.
    - Goes back to sleep.

7. Interrupt Re-enabled
    - If still enabled, GPIO interrupt is re-enabled.
    - System waits for next watermark.