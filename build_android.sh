#!/bin/bash

set -euo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
EXPORT_PATH="${PROJECT_DIR}/releases/android/Panda.apk"
BUILD_DIR="${PROJECT_DIR}/.godot/android-build"

if [[ -n "${GODOT_BIN:-}" ]]; then
    GODOT="${GODOT_BIN}"
elif command -v godot >/dev/null 2>&1; then
    GODOT="$(command -v godot)"
elif [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
    GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
else
    echo "Error: Godot not found. Install Godot or set GODOT_BIN to its executable." >&2
    exit 1
fi

# Keep machine-specific toolchain paths out of the export preset.
if [[ -z "${JAVA_HOME:-}" ]] && command -v brew >/dev/null 2>&1; then
    JAVA_CANDIDATE="$(brew --prefix)/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
    if [[ -x "${JAVA_CANDIDATE}/bin/java" ]]; then
        export JAVA_HOME="${JAVA_CANDIDATE}"
    fi
fi
if [[ -z "${JAVA_HOME:-}" && -x /usr/libexec/java_home ]]; then
    export JAVA_HOME="$(/usr/libexec/java_home -v 17 2>/dev/null || true)"
fi
if [[ -z "${ANDROID_HOME:-}" ]]; then
    for SDK_CANDIDATE in "${ANDROID_SDK_ROOT:-}" "${HOME}/Library/Android/sdk" "${HOME}/Android/Sdk"; do
        if [[ -n "${SDK_CANDIDATE}" && -d "${SDK_CANDIDATE}/platform-tools" ]]; then
            export ANDROID_HOME="${SDK_CANDIDATE}"
            break
        fi
    done
fi

mkdir -p "$(dirname -- "${EXPORT_PATH}")" "${BUILD_DIR}"

echo "Configuring Android toolchain..."
"${GODOT}" --headless --path "${PROJECT_DIR}" \
    --script res://scripts/build/configure_android.gd -- --test-profile

echo "Importing project resources..."
"${GODOT}" --headless --path "${PROJECT_DIR}" --editor --import -- --test-profile

# Godot's conversion cache does not notice changed script property defaults.
# Invalidate only generated cache indexes, never source resources or save data.
for CACHE_INDEX in "${PROJECT_DIR}/.godot/exported/"*/file_cache; do
    if [[ -f "${CACHE_INDEX}" ]]; then
        rm -- "${CACHE_INDEX}"
    fi
done

echo "Building debug APK for Android (ARM64)..."
"${GODOT}" --headless --path "${PROJECT_DIR}" --export-debug "Android" "${BUILD_DIR}/Panda.apk" -- --test-profile

if [[ ! -s "${BUILD_DIR}/Panda.apk" ]]; then
    echo "Error: Godot did not produce an APK." >&2
    exit 1
fi

echo "Checking the selected level starts from the actual APK..."
"${GODOT}" --headless --path "${PROJECT_DIR}" \
    --script res://scripts/build/extract_apk_pack.gd -- \
    "${BUILD_DIR}/Panda.apk" "${BUILD_DIR}/exported-assets.zip" --test-profile
"${GODOT}" --headless --main-pack "${BUILD_DIR}/exported-assets.zip" \
    res://tests/battle/start_selected_level.tscn -- --test-profile

echo "Checking the shop-to-victory player journey from the APK..."
"${GODOT}" --headless --main-pack "${BUILD_DIR}/exported-assets.zip" \
    res://tests/journey/shop_to_victory.tscn -- --test-profile

echo "Checking save JSON and migrations from the APK..."
"${GODOT}" --headless --main-pack "${BUILD_DIR}/exported-assets.zip" \
    res://tests/utils/save_utils.tscn -- --test-profile

echo "Checking save import/export controls from the APK..."
"${GODOT}" --headless --main-pack "${BUILD_DIR}/exported-assets.zip" \
    res://tests/campaign/save_transfer.tscn -- --test-profile \
    "--fixture-root=${PROJECT_DIR}/releases/ui-review/save-fixtures"

mv -f "${BUILD_DIR}/Panda.apk" "${EXPORT_PATH}"
if [[ -f "${BUILD_DIR}/Panda.apk.idsig" ]]; then
    mv -f "${BUILD_DIR}/Panda.apk.idsig" "${EXPORT_PATH}.idsig"
fi
echo "Android APK is ready: ${EXPORT_PATH}"
