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

# 3. Шаблоны правил из templates/ (Viktor45/mh-templates, MIT).
#    Выбранный в CONFIG шаблон копируется в template/ с LF-переводами строк.
#    user_sh-скрипты сами проверяют $CONFIG, поэтому копируются все.
TEMPLATE_SRC=/opt/templates
TEMPLATE_DIR="$WORKDIR/template"
USER_SH_DIR="$WORKDIR/user_sh"
CONFIG="${CONFIG:-default_config.yaml}"
export CONFIG

mkdir -p "$TEMPLATE_DIR" "$USER_SH_DIR"

if [ -d "$TEMPLATE_SRC" ]; then
    for tpl_sh in "$TEMPLATE_SRC"/*/user_sh/*.sh; do
        [ -f "$tpl_sh" ] || continue
        tr -d '\r' < "$tpl_sh" > "$USER_SH_DIR/$(basename "$tpl_sh")"
    done

    if [ "$CONFIG" != "default_config.yaml" ]; then
        tpl_src=""
        for candidate in "$TEMPLATE_SRC/$CONFIG" "$TEMPLATE_SRC"/*/"$CONFIG"; do
            if [ -f "$candidate" ]; then
                tpl_src="$candidate"
                break
            fi
        done

        if [ -n "$tpl_src" ]; then
            tr -d '\r' < "$tpl_src" > "$TEMPLATE_DIR/$CONFIG"
            echo "template: using $CONFIG ($tpl_src)" >&2
        else
            echo "template: WARNING: $CONFIG not found in $TEMPLATE_SRC" >&2
        fi
    fi
fi

exec /entrypoint.sh "$@"
