#!/bin/bash
set -euo pipefail

if [[ $(uname -s) != Darwin ]]; then
    echo "Запусти проверку в терминале macOS." >&2
    exit 1
fi

if [[ $(sysctl -n hw.optional.arm64 2>/dev/null || true) != 1 ]]; then
    echo "Для стенда нужен Mac с Apple Silicon." >&2
    exit 1
fi

printf 'Чип: %s\n' "$(sysctl -n machdep.cpu.brand_string)"
printf 'Версия macOS: %s\n' "$(sw_vers -productVersion)"
printf 'Доступные процессоры: %s\n' "$(sysctl -n hw.logicalcpu)"
printf 'Оперативная память: %s GiB\n' "$(( $(sysctl -n hw.memsize) / 1073741824 ))"
df -h "${LIMA_HOME:-$HOME}" 2>/dev/null || df -h "$HOME"

for tool in brew limactl kubectl helm; do
    if command -v "$tool" >/dev/null 2>&1; then
        printf '%s: установлен\n' "$tool"
    else
        printf '%s: отсутствует\n' "$tool"
    fi
done
