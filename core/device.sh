#!/system/bin/sh

sau_partition_path() {
    find /dev/block -name "$1" 2>/dev/null | head -1
}

sau_device_info() {
    SAU_DEVICE_MODEL="$(getprop ro.product.model)"
    SAU_DEVICE_NAME="$(getprop ro.product.device)"
    SAU_DEVICE_MANUFACTURER="$(getprop ro.product.manufacturer)"
    SAU_ANDROID_VERSION="$(getprop ro.build.version.release)"
    SAU_SDK_VERSION="$(getprop ro.build.version.sdk)"
    SAU_FINGERPRINT="$(getprop ro.build.fingerprint)"
    SAU_HARDWARE="$(getprop ro.hardware)"

    sau_log "Device: $SAU_DEVICE_MANUFACTURER $SAU_DEVICE_MODEL ($SAU_DEVICE_NAME)"
    sau_log "Android: $SAU_ANDROID_VERSION SDK $SAU_SDK_VERSION hardware=$SAU_HARDWARE"
    sau_log "Fingerprint: $SAU_FINGERPRINT"
    sau_log "Partition system: $(sau_partition_path system)"
    sau_log "Partition recovery: $(sau_partition_path recovery)"
    sau_log "Partition userdata: $(sau_partition_path userdata)"

    [ -n "$SAU_DEVICE_NAME" ] && [ -n "$SAU_SDK_VERSION" ] || { sau_error "Device identification failed."; return 1; }
    return 0
}
