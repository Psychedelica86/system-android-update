#!/system/bin/sh

SAU_INTEGRITY_BUSYBOX="${SAU_BUSYBOX:-/system/xbin/busybox}"
command -v sau_log >/dev/null 2>&1 || sau_log() { echo "$*"; }
command -v sau_error >/dev/null 2>&1 || sau_error() { echo "ERROR: $*" >&2; }

sau_integrity_create() {
    SAU_DIR="${1%/}"; SAU_MANIFEST="$2"
    [ -d "$SAU_DIR" ] || { sau_error "Integrity: source directory missing."; return 1; }
    [ -n "$SAU_MANIFEST" ] || { sau_error "Integrity: manifest path empty."; return 1; }
    case "$SAU_MANIFEST" in
        "$SAU_DIR"/*) sau_error "Integrity: manifest must be outside source."; return 1 ;;
    esac
    [ -e "$SAU_MANIFEST" ] && { sau_error "Integrity: manifest already exists."; return 1; }

    SAU_TMP="${SAU_MANIFEST}.tmp"
    : > "$SAU_TMP" || { sau_error "Integrity: cannot create manifest."; return 1; }

    SAU_FAILED=0
    "$SAU_INTEGRITY_BUSYBOX" find "$SAU_DIR" | sort | while IFS= read -r SAU_PATH; do
        [ "$SAU_PATH" = "$SAU_DIR" ] && continue
        SAU_REL="${SAU_PATH#"$SAU_DIR"/}"
        if [ -L "$SAU_PATH" ]; then
            echo "L $(readlink "$SAU_PATH") $SAU_REL"
        elif [ -d "$SAU_PATH" ]; then
            echo "D $SAU_REL"
        elif [ -f "$SAU_PATH" ]; then
            SAU_HASH="$("$SAU_INTEGRITY_BUSYBOX" sha256sum "$SAU_PATH" | awk '{print $1}')"
            [ -n "$SAU_HASH" ] || exit 1
            echo "F $SAU_HASH $SAU_REL"
        else
            echo "UNSUPPORTED $SAU_REL" >&2
            exit 1
        fi
    done >> "$SAU_TMP" || SAU_FAILED=1

    if [ "$SAU_FAILED" -ne 0 ] || [ ! -s "$SAU_TMP" ]; then
        rm -f "$SAU_TMP"
        sau_error "Integrity: manifest generation failed."
        return 1
    fi

    mv "$SAU_TMP" "$SAU_MANIFEST" || { rm -f "$SAU_TMP"; sau_error "Integrity: cannot publish manifest."; return 1; }
    sau_log "Integrity manifest created: $(wc -l < "$SAU_MANIFEST") entries"
    return 0
}

sau_integrity_verify() {
    SAU_DIR="${1%/}"; SAU_MANIFEST="$2"
    [ -d "$SAU_DIR" ] || { sau_error "Integrity: source directory missing."; return 1; }
    [ -r "$SAU_MANIFEST" ] || { sau_error "Integrity: manifest unreadable."; return 1; }

    SAU_ERRORS=0; SAU_CHECKED=0
    while IFS= read -r SAU_LINE; do
        SAU_TYPE="${SAU_LINE%% *}"
        SAU_REST="${SAU_LINE#* }"
        case "$SAU_TYPE" in
            F)
                SAU_HASH="${SAU_REST%% *}"; SAU_REL="${SAU_REST#* }"
                SAU_CHECKED=$((SAU_CHECKED + 1))
                if [ ! -f "$SAU_DIR/$SAU_REL" ] || [ -L "$SAU_DIR/$SAU_REL" ]; then
                    sau_error "Integrity: missing file: $SAU_REL"; SAU_ERRORS=$((SAU_ERRORS + 1)); continue
                fi
                SAU_ACTUAL="$("$SAU_INTEGRITY_BUSYBOX" sha256sum "$SAU_DIR/$SAU_REL" | awk '{print $1}')"
                [ "$SAU_ACTUAL" = "$SAU_HASH" ] || { sau_error "Integrity: hash mismatch: $SAU_REL"; SAU_ERRORS=$((SAU_ERRORS + 1)); }
                ;;
            L)
                SAU_TARGET="${SAU_REST%% *}"; SAU_REL="${SAU_REST#* }"
                SAU_CHECKED=$((SAU_CHECKED + 1))
                [ "$(readlink "$SAU_DIR/$SAU_REL" 2>/dev/null)" = "$SAU_TARGET" ] || { sau_error "Integrity: symlink mismatch: $SAU_REL"; SAU_ERRORS=$((SAU_ERRORS + 1)); }
                ;;
            D)
                SAU_REL="$SAU_REST"
                [ -d "$SAU_DIR/$SAU_REL" ] && [ ! -L "$SAU_DIR/$SAU_REL" ] || { sau_error "Integrity: missing directory: $SAU_REL"; SAU_ERRORS=$((SAU_ERRORS + 1)); }
                ;;
            *) sau_error "Integrity: unknown manifest entry: $SAU_LINE"; SAU_ERRORS=$((SAU_ERRORS + 1)) ;;
        esac
    done < "$SAU_MANIFEST"

    SAU_EXPECTED="$(grep -c '^[FL] ' "$SAU_MANIFEST")"
    SAU_ACTUAL_COUNT="$("$SAU_INTEGRITY_BUSYBOX" find "$SAU_DIR" \( -type f -o -type l \) | wc -l | awk '{print $1}')"
    if [ "$SAU_ACTUAL_COUNT" -ne "$SAU_EXPECTED" ]; then
        sau_error "Integrity: entry count mismatch, manifest=$SAU_EXPECTED actual=$SAU_ACTUAL_COUNT"
        SAU_ERRORS=$((SAU_ERRORS + 1))
    fi

    [ "$SAU_ERRORS" -eq 0 ] || { sau_error "Integrity verify FAILED, errors=$SAU_ERRORS"; return 1; }
    sau_log "Integrity verify PASSED, checked=$SAU_CHECKED"
    return 0
}
