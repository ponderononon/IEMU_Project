cmake_minimum_required(VERSION 3.20.0)
find_package(Zephyr REQUIRED HINTS $ENV{ZEPHYR_BASE})

project(bluetooth_control)

target_sources(app PRIVATE 
    src/main.c
    src/app_controller/app_controller.c
    src/ble/ble_manager.c
    src/ble/imu_stream_service.c
    src/imu/imu_fifo/imu_fifo.c
    src/imu/imu_fifo/lsm6dsl_reg.c
    src/imu/imu_storage/imu_storage.c
    src/imu/imu_debug/imu_debug.c
    )
