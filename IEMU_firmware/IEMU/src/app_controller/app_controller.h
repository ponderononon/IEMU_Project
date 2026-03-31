#ifndef APP_CONTROLLER_H
#define APP_CONTROLLER_H

#include <stdbool.h>

int app_controller_init(void);

int app_controller_start(void);
int app_controller_stop(void);

bool app_controller_is_recording(void);

void app_controller_on_ble_disconnected(void);

#endif
