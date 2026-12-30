#!/system/bin/sh

sau_integrity_manage() {
    if [ "$#" -ne 3 ]; then
        sau_error "Integrity manager: expected MODE SOURCE_DIR MANIFEST."
        return 2
    fi

    SAU_IM_MODE="$1"
    SAU_IM_SOURCE="$2"
    SAU_IM_MANIFEST="$3"

    if [ -z "$SAU_IM_SOURCE" ] || [ -z "$SAU_IM_MANIFEST" ]; then
        sau_error "Integrity manager: empty path argument."
        return 2
    fi

    case "$SAU_IM_MODE" in
        create)
            SAU_IM_FUNCTION="sau_integrity_create"
            ;;
        verify)
            SAU_IM_FUNCTION="sau_integrity_verify"
            ;;
        *)
            sau_error "Integrity manager: unsupported mode: $SAU_IM_MODE"
            return 2
            ;;
    esac

    if ! command -v "$SAU_IM_FUNCTION" >/dev/null 2>&1; then
        sau_error "Integrity manager: function unavailable: $SAU_IM_FUNCTION"
        return 3
    fi

    sau_log "Integrity manager: mode=$SAU_IM_MODE"

    "$SAU_IM_FUNCTION" "$SAU_IM_SOURCE" "$SAU_IM_MANIFEST"
    SAU_IM_RESULT=$?

    if [ "$SAU_IM_RESULT" -eq 0 ]; then
        sau_log "Integrity manager: PASSED"
    else
        sau_error "Integrity manager: FAILED, code=$SAU_IM_RESULT"
    fi

    return "$SAU_IM_RESULT"
}
