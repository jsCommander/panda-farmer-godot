#!/bin/bash

set -euo pipefail
export NO_COLOR=1

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUILD_TYPE="release"
EXPORT_PATH=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --release)
            BUILD_TYPE="release"
            shift
            ;;
        --debug)
            BUILD_TYPE="debug"
            shift
            ;;
        --output)
            if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
                echo "Error: --output requires an APK path." >&2
                exit 1
            fi
            EXPORT_PATH="$2"
            shift 2
            ;;
        --help|-h)
            echo "Usage: $0 [--debug] [--output APK]"
            echo "Default: signed release APK at releases/android/Panda-VERSION.apk (version from export_presets.cfg)."
            echo "Release signing requires one secret: ANDROID_RELEASE_KEY."
            echo "--debug: debug APK at releases/android/Panda.apk; requires ANDROID_DEBUG_KEY."
            echo "Builds locally without uploading or changing the version."
            exit 0
            ;;
        *)
            echo "Error: unknown argument: $1. Use --help." >&2
            exit 1
            ;;
    esac
done

if [[ -z "${EXPORT_PATH}" ]]; then
    EXPORT_PATH="${PROJECT_DIR}/releases/android/Panda.apk"
    if [[ "${BUILD_TYPE}" == "release" ]]; then
        EXPORT_PATH="$(python3 "${PROJECT_DIR}/scripts/build/verify_android_release.py" --output-path)"
    fi
elif [[ "${EXPORT_PATH}" != /* ]]; then
    EXPORT_PATH="${PWD}/${EXPORT_PATH}"
fi
if [[ "${EXPORT_PATH}" != *.apk ]]; then
    echo "Error: --output must have the .apk extension." >&2
    exit 1
fi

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

if [[ "${_PANDA_ANDROID_SIGNING_READY:-}" != "${BUILD_TYPE}" ]]; then
    exec python3 "${PROJECT_DIR}/scripts/build/verify_android_release.py" --build-type "${BUILD_TYPE}" --build-output "${EXPORT_PATH}"
fi
python3 "${PROJECT_DIR}/scripts/build/verify_android_release.py" --build-type "${BUILD_TYPE}"

mkdir -p "${PROJECT_DIR}/.godot/android-build" "${PROJECT_DIR}/temp/ui-review"
touch "${PROJECT_DIR}/temp/.gdignore"
BUILD_DIR="$(mktemp -d "${PROJECT_DIR}/.godot/android-build/${BUILD_TYPE}.XXXXXX")"
LOG_DIR="$(mktemp -d "${PROJECT_DIR}/temp/ui-review/android-${BUILD_TYPE}.XXXXXX")"
echo "Build logs: ${LOG_DIR}"

run_godot() {
    local log_name="$1"
    shift
    "${GODOT}" "$@" 2>&1 | tee "${LOG_DIR}/${log_name}.log"
    if LC_ALL=C sed -E $'s/\033\\[[0-?]*[ -/]*[@-~]//g' "${LOG_DIR}/${log_name}.log" | \
        grep -Ei '^[[:space:]]*((SCRIPT|USER|SHADER)[[:space:]]+)?(ERROR|WARNING):|\[(WARN|WARNING|ERROR)\]|(Parse|Parser|Compile) Error:|Leaked instance:|Resource still in use:'; then
        echo "Error: Godot reported diagnostics; see ${LOG_DIR}/${log_name}.log." >&2
        return 1
    fi
}

echo "Configuring Android toolchain..."
run_godot configure --headless --path "${PROJECT_DIR}" \
    --script res://scripts/build/configure_android.gd -- --test-profile "--${BUILD_TYPE}"

echo "Importing project resources..."
run_godot import --headless --path "${PROJECT_DIR}" --editor --import -- --test-profile

# Godot's conversion cache does not notice changed script property defaults.
# Invalidate only generated cache indexes, never source resources or save data.
for CACHE_INDEX in "${PROJECT_DIR}/.godot/exported/"*/file_cache; do
    if [[ -f "${CACHE_INDEX}" ]]; then
        rm -- "${CACHE_INDEX}"
    fi
done

echo "Building ${BUILD_TYPE} APK for Android (ARM64)..."
run_godot export --headless --path "${PROJECT_DIR}" "--export-${BUILD_TYPE}" "Android" "${BUILD_DIR}/Panda.apk" -- --test-profile

if [[ ! -s "${BUILD_DIR}/Panda.apk" ]]; then
    echo "Error: Godot did not produce an APK." >&2
    exit 1
fi

python3 "${PROJECT_DIR}/scripts/build/verify_android_release.py" --build-type "${BUILD_TYPE}" "${BUILD_DIR}/Panda.apk"

echo "Checking campaign navigation, purchases and battles from the actual APK..."
run_godot extract --headless --path "${PROJECT_DIR}" \
    --script res://scripts/build/extract_apk_pack.gd -- \
    "${BUILD_DIR}/Panda.apk" "${BUILD_DIR}/exported-assets.zip" --test-profile
run_godot campaign --headless --main-pack "${BUILD_DIR}/exported-assets.zip" \
    res://tests/game/campaign/play_campaign.tscn -- --test-profile

echo "Checking the shop-to-victory player journey from the APK..."
run_godot journey --headless --main-pack "${BUILD_DIR}/exported-assets.zip" \
    res://tests/game/journey/shop_to_victory.tscn -- --test-profile

echo "Checking save normalization and migrations from the APK..."
run_godot saves --headless --main-pack "${BUILD_DIR}/exported-assets.zip" \
    res://tests/game/utils/save_utils.tscn -- --test-profile

mkdir -p "$(dirname -- "${EXPORT_PATH}")"
mv -f "${BUILD_DIR}/Panda.apk" "${EXPORT_PATH}"
if [[ -f "${BUILD_DIR}/Panda.apk.idsig" ]]; then
    mv -f "${BUILD_DIR}/Panda.apk.idsig" "${EXPORT_PATH}.idsig"
fi
if [[ "${BUILD_TYPE}" == "release" ]]; then
    (
        cd -- "$(dirname -- "${EXPORT_PATH}")"
        shasum -a 256 "$(basename -- "${EXPORT_PATH}")" > "$(basename -- "${EXPORT_PATH}").sha256"
    )
fi
echo "Android APK is ready: ${EXPORT_PATH}"
