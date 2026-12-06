#!/bin/sh
# ---------------------------------------------------------------------------
#  Тонкий слой совместимости для Docker Desktop / WSL2.
#
#  Этот файл — оригинальный код проекта. Он НЕ заменяет и НЕ копирует
#  entrypoint upstream: после подготовки окружения управление передаётся
#  штатному /entrypoint.sh базового образа.
# ---------------------------------------------------------------------------

WORKDIR="${WORKDIR:-/etc/mihomo}"

# 1. AWG-конфиги, сохранённые в Windows, приходят с CRLF.
if [ -d "$WORKDIR/awg" ]; then
    find "$WORKDIR/awg" -type f -name '*.conf' 2>/dev/null | while IFS= read -r conf; do
        if grep -q "$(printf '\r')" "$conf" 2>/dev/null; then
            tr -d '\r' < "$conf" > "$conf.lf" && mv "$conf.lf" "$conf"
        fi
    done
fi

# 2. Секрет API и веб-панели mihomo.
#    API отвечает с CORS "*", поэтому пустой секрет позволяет любому
#    открытому в браузере сайту управлять прокси.
if [ -z "${UI_SECRET:-}" ]; then
    secret_file="$WORKDIR/.ui_secret"
    if [ ! -s "$secret_file" ]; then
        (umask 077; tr -d '-' < /proc/sys/kernel/random/uuid > "$secret_file")
    fi
    UI_SECRET="$(cat "$secret_file")"
fi
export UI_SECRET

exec /entrypoint.sh "$@"
