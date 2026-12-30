#!/system/bin/sh

SAU_BUSYBOX="${SAU_BUSYBOX:-/system/xbin/busybox}"
BASE="${BASE:-/data/adb/sau/data}"

# sau_install_prepare PKG SOURCE_DIR DEST_DIR DATA_VER SYSTEM_VER
# Stages verified payload at $BASE/work/payload<DEST_DIR>, writes manifest.
sau_install_prepare() {
    [ "$#" -eq 5 ] || { sau_error "Installer: expected PKG SOURCE DEST DATA_VER SYSTEM_VER."; return 2; }
    SAU_PKG="$1"; SAU_SOURCE="$2"; SAU_DEST="$3"; SAU_DATA_VER="$4"; SAU_SYSTEM_VER="$5"

    case "$SAU_PKG" in ''|*[!A-Za-z0-9._]*|.*|*..*|*.) sau_error "Installer: invalid package name."; return 2 ;; esac
    case "$SAU_SOURCE" in /data/app/*) ;; *) sau_error "Installer: invalid source path."; return 2 ;; esac
    case "$SAU_DEST" in /system/app/*|/system/priv-app/*) ;; *) sau_error "Installer: invalid destination path."; return 2 ;; esac
    case "$SAU_DATA_VER:$SAU_SYSTEM_VER" in *[!0-9:]*|:*|*:) sau_error "Installer: invalid versions."; return 2 ;; esac
    [ "$SAU_DATA_VER" -gt "$SAU_SYSTEM_VER" ] || { sau_error "Installer: source not newer."; return 2; }
    [ -d "$SAU_SOURCE" ] && [ ! -L "$SAU_SOURCE" ] && [ -f "$SAU_SOURCE/base.apk" ] || { sau_error "Installer: source validation failed."; return 2; }
    [ -d "$SAU_DEST" ] && [ ! -L "$SAU_DEST" ] || { sau_error "Installer: destination validation failed."; return 2; }

    SAU_META="$(sau_installer_apk_meta "$SAU_SOURCE/base.apk")" || { sau_error "Installer: cannot read APK metadata."; return 4; }
    [ "$SAU_META" = "$SAU_PKG|$SAU_DATA_VER" ] || { sau_error "Installer: APK package/version mismatch: $SAU_META"; return 4; }
    sau_log "Installer: $SAU_PKG APK metadata VERIFIED"

    for SAU_ITEM in "$SAU_SOURCE"/*; do
        [ -e "$SAU_ITEM" ] || continue
        case "${SAU_ITEM##*/}" in
            *.apk|lib|oat) ;;
            *) sau_error "Installer: unsupported source object: ${SAU_ITEM##*/}"; return 4 ;;
        esac
    done

    SAU_STAGE="$BASE/work/payload$SAU_DEST"
    SAU_MANIFEST="$BASE/work/payload$SAU_DEST.manifest"
    [ -e "$SAU_STAGE" ] && { sau_error "Installer: payload already staged for $SAU_PKG"; return 3; }
    mkdir -p "${SAU_STAGE%/*}" || return 3
    mkdir "$SAU_STAGE" || return 3

    if ! "$SAU_BUSYBOX" cp -R "$SAU_SOURCE"/*.apk "$SAU_STAGE"/; then
        rm -rf "$SAU_STAGE"; sau_error "Installer: payload copy failed."; return 5
    fi
    if [ -d "$SAU_SOURCE/lib" ]; then
        "$SAU_BUSYBOX" cp -R "$SAU_SOURCE/lib" "$SAU_STAGE"/ || { rm -rf "$SAU_STAGE"; sau_error "Installer: lib copy failed."; return 5; }
    fi

    chown -R 0:0 "$SAU_STAGE"
    find "$SAU_STAGE" -type d -exec chmod 755 {} \;
    find "$SAU_STAGE" -type f -name '*.apk' -exec chmod 644 {} \;
    find "$SAU_STAGE" -type f -name '*.so' -exec chmod 755 {} \;

    SAU_META="$(sau_installer_apk_meta "$SAU_STAGE/base.apk")" || { rm -rf "$SAU_STAGE"; sau_error "Installer: staged APK unreadable."; return 8; }
    [ "$SAU_META" = "$SAU_PKG|$SAU_DATA_VER" ] || { rm -rf "$SAU_STAGE"; sau_error "Installer: staged APK mismatch."; return 8; }

    sau_integrity_manage create "$SAU_STAGE" "$SAU_MANIFEST" || { rm -rf "$SAU_STAGE"; return 8; }
    sau_integrity_manage verify "$SAU_STAGE" "$SAU_MANIFEST" || { rm -rf "$SAU_STAGE" "$SAU_MANIFEST"; return 8; }

    sau_log "Installer: payload staged for $SAU_PKG at $SAU_STAGE"
    echo "$SAU_PKG|$SAU_SOURCE|$SAU_DEST|$SAU_DATA_VER|$SAU_SYSTEM_VER" >> "$BASE/work/payload/plan.txt"
    return 0
}

sau_installer_apk_meta() {
    if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
        return 1
    fi

    /system/xbin/unzip -p "$1" AndroidManifest.xml |
    od -An -v -tu1 |
    "$SAU_BUSYBOX" awk '
    function u16(p) {
        return b[p] + b[p+1] * 256
    }
    function u32(p) {
        return b[p] + b[p+1] * 256 + b[p+2] * 65536 + b[p+3] * 16777216
    }
    function getstr(i, p, n, len, c, s, j) {
        if (i < 0 || i >= sc) return ""
        p = dataStart + offsets[i]
        if (utf8) {
            len = b[p++]
            if (len >= 128) len = (len - 128) * 256 + b[p++]
            n = b[p++]
            if (n >= 128) n = (n - 128) * 256 + b[p++]
            s = ""
            for (j = 0; j < n; j++) s = s sprintf("%c", b[p+j])
            return s
        }
        len = u16(p)
        p += 2
        s = ""
        for (j = 0; j < len; j++) {
            c = u16(p + j*2)
            s = s sprintf("%c", c)
        }
        return s
    }
    {
        for (i = 1; i <= NF; i++) b[++sz] = $i
    }
    END {
        if (sz < 8 || u16(1) != 3) exit 1
        pos = 9
        while (pos + 7 <= sz) {
            type = u16(pos)
            hsize = u16(pos+2)
            csize = u32(pos+4)
            if (csize < hsize || pos+csize-1 > sz) exit 1
            if (type == 1) {
                sc = u32(pos+8)
                flags = u32(pos+16)
                stringsStart = u32(pos+20)
                utf8 = and(flags, 256) != 0
                dataStart = pos + stringsStart
                offStart = pos + hsize
                for (i = 0; i < sc; i++)
                    offsets[i] = u32(offStart+i*4)
            }
            if (type == 258 && sc > 0) {
                nameIndex = u32(pos+20)
                elemName = getstr(nameIndex)
                if (elemName == "manifest") {
                    attrStart = u16(pos+24)
                    attrSize = u16(pos+26)
                    attrCount = u16(pos+28)
                    firstAttr = pos + 16 + attrStart
                    for (i = 0; i < attrCount; i++) {
                        a = firstAttr + i*attrSize
                        name = getstr(u32(a+4))
                        raw = u32(a+8)
                        valueType = b[a+15]
                        valueData = u32(a+16)
                        if (name == "package") pkg = getstr(raw)
                        if (name == "versionCode") {
                            if (raw != 4294967295) vc = getstr(raw)
                            else if (valueType == 16 || valueType == 17) vc = valueData
                        }
                    }
                }
            }
            pos += csize
        }
        if (pkg !~ /^[A-Za-z0-9._]+$/ || vc !~ /^[0-9]+$/) exit 1
        print pkg "|" vc
    }'
}
