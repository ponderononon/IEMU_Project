#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <SEGGER_RTT.h>

#include "app_controller/app_controller.h"
#include "ble/ble_manager.h"
#include "imu/imu_fifo/imu_fifo.h"
#include "imu/imu_debug/imu_debug.h"
#include "ble/imu_stream_service.h"
#include <zephyr/storage/flash_map.h>
#include <pm_config.h>
#include "imu/imu_storage/imu_storage.h"

/* Logging Setup */
LOG_MODULE_REGISTER(main, LOG_LEVEL_INF);

const struct flash_area *imu_fa;

int main(void)
{
/* Segger RTT init */
        k_sleep(K_SECONDS(1));

        SEGGER_RTT_Init();
        SEGGER_RTT_WriteString(0, "RTT ready\n");

/* Application start */
        LOG_INF("Starting Bluetooth Control Project\n");

        int err;

        LOG_INF("System boot");

        err = app_controller_init();
        if (err) {
                return err;
        }

        
        err = flash_area_open(FIXED_PARTITION_ID(imu_log), &imu_fa);
        if (err) {
                LOG_ERR("Failed to open imu_log partition (%d)", err );
                return;
        }

        /* Initialize storage module */
        err = imu_storage_init(imu_fa);
        if (err) {
                LOG_ERR("IMU storage init failed (%d)", err);
                return err;
        }

        err = imu_fifo_init();
        if (err) {
                return err;
        } 

        
        err = ble_manager_init();
        if (err) {
                return err;
        }

        
        err = imu_stream_service_init();
        if (err) {
                return err;
        }

        err = imu_debug_init();
        if (err) {
                return err;
        }

        ble_manager_start_advertising();
        

        while (1) {
                k_sleep(K_FOREVER);
        }
}