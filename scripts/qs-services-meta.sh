#!/bin/bash
# Resuelve que paquete (si alguno) es dueño de cada archivo recibido.
# Salida TSV: ruta <TAB> paquete   (paquete vacio si nadie lo tiene)
# LC_ALL=C para que los mensajes sean estables y parseables.

[ $# -eq 0 ] && exit 0

existing=()
for f in "$@"; do
    [ -e "$f" ] && existing+=("$f")
done
[ ${#existing[@]} -eq 0 ] && exit 0

LC_ALL=C pacman -Qo -- "${existing[@]}" 2>&1 | while IFS= read -r line; do
    case "$line" in
        *" is owned by "*)
            path=${line%% is owned by *}
            pkg=${line#* is owned by }
            printf '%s\t%s\n' "$path" "${pkg%% *}"
            ;;
        *"No package owns "*)
            printf '%s\t\n' "${line##*No package owns }"
            ;;
    esac
done
exit 0
