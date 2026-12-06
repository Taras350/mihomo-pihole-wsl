#!/bin/sh
# Переключает шаблон правил mihomo (CONFIG в .env) и перезапускает контейнер.
# Использование:
#   ./scripts/use-template.sh              # интерактивное меню
#   ./scripts/use-template.sh stargate-lite.yaml
#   NO_RESTART=1 ./scripts/use-template.sh stargate-nano.yaml

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(dirname "$SCRIPT_DIR")
TPL_ROOT="$ROOT/templates"
ENV_FILE="$ROOT/.env"

[ -f "$ENV_FILE" ] || { echo "Не найден .env. Скопируйте .env.example в .env." >&2; exit 1; }

list_templates() {
    echo "default_config.yaml"
    find "$TPL_ROOT" -maxdepth 1 -type f -name '*.yaml' 2>/dev/null | sed 's#.*/##' | sort
    find "$TPL_ROOT" -mindepth 2 -maxdepth 2 -type f -name '*.yaml' 2>/dev/null | sed 's#.*/##' | sort
}

TEMPLATES=$(list_templates)

NAME="${1:-}"
if [ -z "$NAME" ]; then
    echo ""
    echo "Доступные шаблоны правил:"
    i=1
    for t in $TEMPLATES; do
        printf '  %2d. %s\n' "$i" "$t"
        i=$((i + 1))
    done
    echo ""
    printf 'Введите номер шаблона (Enter — отмена): '
    read -r answer || answer=""
    [ -n "$answer" ] || { echo "Отменено."; exit 0; }
    NAME=$(echo "$TEMPLATES" | sed -n "${answer}p")
    [ -n "$NAME" ] || { echo "Нет такого пункта: $answer" >&2; exit 1; }
fi

echo "$TEMPLATES" | grep -qx "$NAME" || {
    echo "Шаблон '$NAME' не найден. Доступны: $(echo "$TEMPLATES" | tr '\n' ' ')" >&2
    exit 1
}

if grep -qE '^[[:space:]]*CONFIG=' "$ENV_FILE"; then
    sed -i -E "s#^[[:space:]]*CONFIG=.*#CONFIG=$NAME#" "$ENV_FILE"
else
    printf '\n# Выбранный шаблон правил\nCONFIG=%s\n' "$NAME" >> "$ENV_FILE"
fi

echo "Шаблон: $NAME"
echo "CONFIG записан в $ENV_FILE"

if [ "${NO_RESTART:-0}" = "1" ]; then
    echo "Перезапуск пропущен (NO_RESTART=1)."
    exit 0
fi

cd "$ROOT"
docker compose up -d --force-recreate mihomo
echo "Готово. Панель: http://127.0.0.1:9090/ui/"
