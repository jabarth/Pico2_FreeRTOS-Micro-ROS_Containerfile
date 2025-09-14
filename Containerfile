FROM ubuntu:24.04 AS picotool
RUN apt-get update && apt-get upgrade -y && apt-get install -y \
    cmake \
    gcc-arm-none-eabi \
    libnewlib-arm-none-eabi \
    libstdc++-arm-none-eabi-newlib \
    build-essential \
    git \
    python3 \
    python3-pip \
    python3-venv \
    libusb-1.0-0-dev \
    pkg-config
RUN git clone https://github.com/raspberrypi/pico-sdk /pico-sdk && \
    cd /pico-sdk && \
    git submodule update --init
ENV PICO_SDK_PATH=/pico-sdk
RUN git clone https://github.com/raspberrypi/picotool /picotool-src && \
    cd /picotool-src && \
    mkdir build && \
    cd build && \
    cmake .. && \
    make && \
    mkdir -p /usr/local/bin/ && \
    cp picotool /usr/local/bin/picotool && \
    rm -rf /picotool-src && \
    /usr/local/bin/picotool version
FROM picotool:latest as microros-builder
RUN git clone https://github.com/jondurrant/RPIPicoMicroROS_USB_UART /usb_transport
RUN ls -alR /usb_transport
RUN git clone https://github.com/micro-ROS/micro_ros_raspberrypi_pico_sdk /micro_ros_raspberrypi_pico_sdk
FROM picotool:latest AS freertos-builder
WORKDIR /app
RUN mkdir -p src config lib
COPY --from=microros-builder /micro_ros_raspberrypi_pico_sdk/libmicroros /app/lib/microros
COPY --from=microros-builder /usb_transport/src/pico_usb_transports.h /app/lib/microros/include/pico_usb_transports.h
COPY --from=microros-builder /usb_transport/src/pico_usb_transport.c /app/src/pico_usb_transport.c
RUN cd lib && \
    git clone https://github.com/FreeRTOS/FreeRTOS-Kernel && \
    git clone https://github.com/FreeRTOS/FreeRTOS-Kernel-Community-Supported-Ports
RUN cat <<'EOF' > CMakeLists.txt
cmake_minimum_required(VERSION 3.12)
set(NAME morse-blink)
set(PICO_BOARD pico2)
set(PICO_PLATFORM rp2350)
include($ENV{PICO_SDK_PATH}/external/pico_sdk_import.cmake)
project(${NAME} C CXX ASM)
set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)
pico_sdk_init()
# Add micro-ROS
add_library(microros STATIC IMPORTED)
set_property(TARGET microros PROPERTY IMPORTED_LOCATION ${CMAKE_CURRENT_LIST_DIR}/lib/microros/libmicroros.a)
include_directories(lib/microros/include)
# FreeRTOS setup (using community port\'s CMakeLists.txt)
set(FREERTOS_KERNEL_PATH ${CMAKE_CURRENT_LIST_DIR}/lib/FreeRTOS-Kernel)
set(FREERTOS_COMMUNITY_PATH ${CMAKE_CURRENT_LIST_DIR}/lib/FreeRTOS-Kernel-Community-Supported-Ports)
set(FREERTOS_PORT_PATH ${FREERTOS_COMMUNITY_PATH}/GCC/RP2350_ARM_NTZ)
set(FREERTOS_CONFIG_FILE_DIRECTORY ${CMAKE_CURRENT_LIST_DIR}/config)
add_subdirectory(${FREERTOS_PORT_PATH} FreeRTOS-Kernel-Port)
add_executable(${NAME}
    src/main.c
    src/pico_usb_transport.c
)
target_link_libraries(${NAME}
    pico_stdlib
    pico_stdio_usb
    FreeRTOS-Kernel
    FreeRTOS-Kernel-Heap4
    microros
)
pico_enable_stdio_uart(${NAME} 1)
target_compile_definitions(${NAME} PRIVATE
    PICO_STDIO_USB_CONNECT_WAIT_TIMEOUT_MS=0
)
pico_add_extra_outputs(${NAME})
EOF
RUN cat <<'EOF' > config/FreeRTOSConfig.h
#ifndef FREERTOS_CONFIG_H
#define FREERTOS_CONFIG_H
/* RP2350 specific */
#define configSUPPORT_PICO_SYNC_INTEROP 1
#define configSUPPORT_PICO_TIME_INTEROP 1
#define configENABLE_FPU 1
#define configENABLE_MPU 0
#define configENABLE_TRUSTZONE 0
#define configRUN_FREERTOS_SECURE_ONLY 1
#define configUSE_PREEMPTION 1
#define configUSE_PORT_OPTIMISED_TASK_SELECTION 0
#define configUSE_TICKLESS_IDLE 0
#define configCPU_CLOCK_HZ (133000000)
#define configTICK_RATE_HZ 1000
#define configMAX_PRIORITIES 5
#define configMINIMAL_STACK_SIZE 256
#define configMAX_TASK_NAME_LEN 16
#define configUSE_16_BIT_TICKS 0
#define configIDLE_SHOULD_YIELD 1
#define configUSE_MUTEXES 1
#define configUSE_RECURSIVE_MUTEXES 1
#define configUSE_COUNTING_SEMAPHORES 1
#define configUSE_ALTERNATIVE_API 0
#define configQUEUE_REGISTRY_SIZE 10
#define configUSE_QUEUE_SETS 0
#define configUSE_TIME_SLICING 0
#define configUSE_NEWLIB_REENTRANT 0
#define configENABLE_BACKWARD_COMPATIBILITY 0
#define configNUM_THREAD_LOCAL_STORAGE_POINTERS 5
#define configSTACK_DEPTH_TYPE uint16_t
#define configMESSAGE_BUFFER_LENGTH_TYPE size_t
/* Memory allocation related definitions. */
#define configSUPPORT_STATIC_ALLOCATION 0
#define configSUPPORT_DYNAMIC_ALLOCATION 1
#define configTOTAL_HEAP_SIZE 20000
#define configAPPLICATION_ALLOCATED_HEAP 0
#define configSTACK_ALLOCATION_FROM_SEPARATE_HEAP 0
/* Hook function related definitions. */
#define configUSE_IDLE_HOOK 0
#define configUSE_TICK_HOOK 0
#define configCHECK_FOR_STACK_OVERFLOW 0
#define configUSE_MALLOC_FAILED_HOOK 0
#define configUSE_DAEMON_TASK_STARTUP_HOOK 0
#define configUSE_SB_COMPLETED_CALLBACK 0
/* Run time and task stats gathering related definitions. */
#define configGENERATE_RUN_TIME_STATS 0
#define configUSE_TRACE_FACILITY 1
#define configUSE_STATS_FORMATTING_FUNCTIONS 0
/* Co-routine related definitions. */
#define configUSE_CO_ROUTINES 0
#define configMAX_CO_ROUTINE_PRIORITIES 1
/* Software timer related definitions. */
#define configUSE_TIMERS 1
#define configTIMER_TASK_PRIORITY 3
#define configTIMER_QUEUE_LENGTH 10
#define configTIMER_TASK_STACK_DEPTH configMINIMAL_STACK_SIZE
/* Interrupt nesting behaviour configuration. */
#define configKERNEL_INTERRUPT_PRIORITY 255
#define configMAX_SYSCALL_INTERRUPT_PRIORITY 16
#define configMAX_API_CALL_INTERRUPT_PRIORITY 16
/* SMP cores. */
#define configNUMBER_OF_CORES 2
#define configTICK_CORE 0
#define configRUN_MULTIPLE_PRIORITIES 1 // Optimized for SMP scheduling
#define configUSE_CORE_AFFINITY 1
#define configMAX_PRIORITIES_PER_CORE 5 // Match max priorities
/* Define to trap errors during development. */
#define configASSERT(x) if ((x) == 0) {for (;;) {}}
/* FreeRTOS MPU specific definitions. */
#define configINCLUDE_APPLICATION_DEFINED_PRIVILEGED_FUNCTIONS 0
#define configTOTAL_MPU_REGIONS 8 /* Default value. */
#define configTEX_S_C_B_FLASH 0x07UL /* Default value. */
#define configTEX_S_C_B_SRAM 0x07UL /* Default value. */
#define configENFORCE_SYSTEM_CALLS_FROM_KERNEL_ONLY 1
#define configALLOW_UNPRIVILEGED_CRITICAL_SECTIONS 0
#define configUSE_TASK_NOTIFICATIONS 1
#define configRECORD_STACK_HIGH_ADDRESS 1
#define configUSE_PASSIVE_IDLE_HOOK 1
/* Optional functions - most linkers will remove unused functions anyway. */
#define INCLUDE_vTaskPrioritySet 1
#define INCLUDE_uxTaskPriorityGet 1
#define INCLUDE_vTaskDelete 1
#define INCLUDE_vTaskSuspend 1
#define INCLUDE_xResumeFromISR 1
#define INCLUDE_vTaskDelayUntil 1
#define INCLUDE_vTaskDelay 1
#define INCLUDE_xTaskGetSchedulerState 1
#define INCLUDE_xTaskGetCurrentTaskHandle 1
#define INCLUDE_uxTaskGetStackHighWaterMark 0
#define INCLUDE_xTaskGetIdleTaskHandle 0
#define INCLUDE_eTaskGetState 0
#define INCLUDE_xEventGroupSetBitsFromISR 1 // Fixed: plural "Bits" for SMP inter-core sync
#define INCLUDE_xTimerPendFunctionCall 1 // Required for xEventGroupSetBitsFromISR in SMP
#define INCLUDE_xTaskAbortDelay 0
#define INCLUDE_xTaskGetHandle 0
#define INCLUDE_xTaskResumeFromISR 1
/* A header file that defines trace macro can be included here. */
#endif /* FREERTOS_CONFIG_H */
EOF
RUN cat <<'EOF' > src/main.c
#include "FreeRTOS.h"
#include "task.h"
#include "queue.h"      // Added for QueueHandle_t and queue functions
#include "semphr.h"     // Added for SemaphoreHandle_t and semaphore/mutex functions
#include "pico/stdlib.h"
#include <stdio.h>
#include <rcl/rcl.h>
#include <rcl/error_handling.h>
#include <rclc/rclc.h>
#include <rclc/executor.h>
#include <std_msgs/msg/int32.h>
#include <std_msgs/msg/bool.h>
#include <rmw_microros/rmw_microros.h>
#include "pico_usb_transports.h"

#define LED_PIN 25

// Morse code timing (in milliseconds)
#define DOT_DURATION 200
#define DASH_DURATION 600
#define SYMBOL_GAP 200
#define LETTER_GAP 600
#define WORD_GAP 1400

// Globals for shared resources
rclc_support_t support;
rcl_publisher_t count_publisher;
rcl_publisher_t led_publisher;
rcl_node_t count_node;
rcl_node_t led_node;
QueueHandle_t ledQueue;
SemaphoreHandle_t rosMutex;

void vApplicationPassiveIdleHook(void) {
    // Stub for passive idle on secondary core; add sleep/low-power code if needed
}

// Function to blink LED for a Morse code symbol (dot or dash)
void morse_blink(bool is_dot, std_msgs__msg__Bool *msg) {
    gpio_put(LED_PIN, 1); // LED on
    msg->data = true;
    xQueueSend(ledQueue, &msg->data, portMAX_DELAY); // Notify ROS task
    vTaskDelay(pdMS_TO_TICKS(is_dot ? DOT_DURATION : DASH_DURATION));
    gpio_put(LED_PIN, 0); // LED off
    msg->data = false;
    xQueueSend(ledQueue, &msg->data, portMAX_DELAY); // Notify ROS task
    vTaskDelay(pdMS_TO_TICKS(SYMBOL_GAP)); // Inter-symbol gap
}

// Function to blink a single Morse code letter
void morse_letter(const char *pattern, std_msgs__msg__Bool *msg) {
    for (int i = 0; pattern[i] != '\0'; i++) {
        morse_blink(pattern[i] == '.', msg);
    }
}

bool ping_agent() {
    const int timeout_ms = 1000;
    const uint8_t attempts = 1;
    rcl_ret_t ret = rmw_uros_ping_agent(timeout_ms, attempts);
    return (ret == RCL_RET_OK);
}

void blink_task(void *pvParameters) {
    std_msgs__msg__Bool msg; // Local message for queue
    // Morse code for "HELLO" (.... . .-.. .-.. ---)
    const char *morse_hello[] = {
        "....", // H
        ".",    // E
        ".-..", // L
        ".-..", // L
        "---"   // O
    };
    while (true) {
        // Handle Morse blink
        for (int i = 0; i < 5; i++) {
            morse_letter(morse_hello[i], &msg);
            vTaskDelay(pdMS_TO_TICKS(LETTER_GAP)); // Inter-letter gap
        }
        vTaskDelay(pdMS_TO_TICKS(WORD_GAP)); // Inter-word gap
    }
}

void ros_task(void *pvParameters) {
    std_msgs__msg__Int32 count_msg = {0};
    std_msgs__msg__Bool led_msg;
    printf("ros_task started\r\n");
    // Wait for agent initially
    while (!ping_agent()) {
        vTaskDelay(pdMS_TO_TICKS(1000));
        printf("Waiting for agent...\r\n");
    }
    printf("Agent connected\r\n");
    while (true) {
        if (ping_agent()) {
            // Receive and publish LED states (non-blocking)
            while (xQueueReceive(ledQueue, &led_msg.data, 0) == pdTRUE) {
                xSemaphoreTake(rosMutex, portMAX_DELAY);
                rcl_publish(&led_publisher, &led_msg, NULL);
                xSemaphoreGive(rosMutex);
            }
            // Publish count
            xSemaphoreTake(rosMutex, portMAX_DELAY);
            rcl_publish(&count_publisher, &count_msg, NULL);
            xSemaphoreGive(rosMutex);
            printf("Published count: %d\r\n", count_msg.data);
            count_msg.data++;
        } else {
            printf("Agent disconnected\r\n");
        }
        vTaskDelay(pdMS_TO_TICKS(1000)); // Loop delay
    }
}

int main() {
    stdio_init_all();
    printf("After stdio_init_all\r\n");
    gpio_init(LED_PIN);
    gpio_set_dir(LED_PIN, GPIO_OUT);
    // Toggle LED for visual confirm (use sleep_ms pre-scheduler)
    gpio_put(LED_PIN, 1); sleep_ms(500); gpio_put(LED_PIN, 0);
    printf("After GPIO init\r\n");
    // Set custom USB transport globally (before any micro-ROS init)
    rmw_uros_set_custom_transport(
        true,
        NULL,
        pico_usb_transport_open,
        pico_usb_transport_close,
        pico_usb_transport_write,
        pico_usb_transport_read
    );
    printf("After set custom transport\r\n");
    // Create micro-ROS support
    rcl_allocator_t allocator = rcl_get_default_allocator();
    rclc_support_init(&support, 0, NULL, &allocator);
    printf("After support init\r\n");
    // Create nodes and publishers
    rclc_node_init_default(&count_node, "pico_node_count", "", &support);
    rclc_publisher_init_default(
        &count_publisher,
        &count_node,
        ROSIDL_GET_MSG_TYPE_SUPPORT(std_msgs, msg, Int32),
        "pico_publisher");
    rclc_node_init_default(&led_node, "pico_node_blink", "", &support);
    rclc_publisher_init_default(
        &led_publisher,
        &led_node,
        ROSIDL_GET_MSG_TYPE_SUPPORT(std_msgs, msg, Bool),
        "LED_state");
    // Create queue and mutex
    ledQueue = xQueueCreate(10, sizeof(bool));
    rosMutex = xSemaphoreCreateMutex();
    // Create tasks
    TaskHandle_t blinkHandle, rosHandle;
    xTaskCreate(blink_task, "blink_task", 2048, NULL, 1, &blinkHandle);
    vTaskCoreAffinitySet(blinkHandle, (1 << 0)); // Pin to core 0
    xTaskCreate(ros_task, "ros_task", 4096, NULL, 1, &rosHandle);
    vTaskCoreAffinitySet(rosHandle, (1 << 1)); // Pin to core 1
    printf("After task create\r\n");
    vTaskStartScheduler();
    printf("Scheduler started\r\n"); // Won't print if scheduler starts successfully
    while(1){};
    return 0;
}
EOF
RUN mkdir build && \
    cd build && \
    cmake -DPICOTOOL_EXECUTABLE=/usr/local/bin/picotool .. && \
    make -j$(nproc)
FROM scratch AS freertos-firmware-uf2
COPY --from=freertos-builder:latest /app/build/morse-blink.uf2 /firmware.uf2
