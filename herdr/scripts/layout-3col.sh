#!/usr/bin/env bash
# Layout de 3 colunas para o Herdr: lateral (25%) | centro largo (50%) | lateral (25%)
# Equivalente ao ~/.tmux/scripts/layout-3col.sh
# Uso: layout-3col.sh new|apply [side_percent]
set -euo pipefail

mode="${1:-new}"
side="${2:-25}"

if [[ ! "$side" =~ ^[0-9]+$ ]] || (( side < 10 || side > 45 )); then
    echo "layout-3col: side deve ser entre 10 e 45 (padrão 25)" >&2
    exit 1
fi

# Localiza o pane enfocado ou o atual
get_focused_pane() {
    local pane
    pane=$(herdr pane layout 2>/dev/null | jq -r '.result.layout.focused_pane_id // empty' 2>/dev/null || true)
    if [[ -z "$pane" ]]; then
        pane="${HERDR_PANE_ID:-}"
    fi
    if [[ -z "$pane" ]]; then
        pane=$(herdr pane current 2>/dev/null | jq -r '.result.pane.pane_id // empty' 2>/dev/null || true)
    fi
    printf '%s' "$pane"
}

# Ajusta a razão de split de um pane em passos <= 0.5 (limite do herdr pane resize)
resize_to_ratio() {
    local pane_id="$1" current_width="$2" parent_width="$3" target_ratio="$4" grow_dir="$5" shrink_dir="$6"
    local dir delta step
    read -r dir delta < <(awk -v cw="$current_width" -v pw="$parent_width" -v tr="$target_ratio" -v gd="$grow_dir" -v sd="$shrink_dir" '
        BEGIN {
            if (pw <= 0) { print "none 0"; exit }
            cr = cw / pw
            d = tr - cr
            if (d > 0.002) printf "%s %.6f\n", gd, d
            else if (d < -0.002) printf "%s %.6f\n", sd, -d
            else print "none 0"
        }')

    while [[ "$dir" != "none" ]] && awk -v d="$delta" 'BEGIN { exit !(d > 0.002) }'; do
        step=$(awk -v d="$delta" 'BEGIN { printf "%.4f", (d > 0.5 ? 0.5 : d) }')
        herdr pane resize --pane "$pane_id" --direction "$dir" --amount "$step" >/dev/null 2>&1 || break
        delta=$(awk -v d="$delta" -v s="$step" 'BEGIN { printf "%.6f", d - s }')
    done
}

case "$mode" in
new)
    target_pane="$(get_focused_pane)"
    pane_arg=()
    if [[ -n "$target_pane" ]]; then
        pane_arg=("$target_pane")
    else
        pane_arg=(--current)
    fi

    # 1. Split à direita: --ratio define a fração do pane esquerdo (existente)
    ratio1=$(awk -v s="$side" 'BEGIN { printf "%.4f", s / 100 }')
    res1=$(herdr pane split "${pane_arg[@]}" --direction right --ratio "$ratio1" --focus 2>/dev/null || true)
    center_pane=$(jq -r '.result.pane.pane_id // .result.pane_id // empty' <<< "$res1" 2>/dev/null || true)

    # 2. Divide a seção direita mantendo (100 - 2*side)/(100 - side) no centro
    ratio2=$(awk -v s="$side" 'BEGIN { printf "%.4f", (100 - 2 * s) / (100 - s) }')
    if [[ -n "$center_pane" ]]; then
        res2=$(herdr pane split "$center_pane" --direction right --ratio "$ratio2" --no-focus 2>/dev/null || true)
        right_pane=$(jq -r '.result.pane.pane_id // .result.pane_id // empty' <<< "$res2" 2>/dev/null || true)
        if [[ -n "$right_pane" ]]; then
            herdr pane focus --pane "$right_pane" --direction left >/dev/null 2>&1 || true
        fi
    else
        herdr pane split --current --direction right --ratio "$ratio2" --no-focus >/dev/null 2>&1 || true
    fi
    ;;
apply)
    layout_json=$(herdr pane layout 2>/dev/null || true)
    pane_count=$(jq -r '.result.layout.panes | length // 0' <<< "$layout_json" 2>/dev/null || echo 0)

    if (( pane_count != 3 )); then
        herdr notification send "layout-3col" "A aba precisa ter exatamente 3 panes para aplicar (tem $pane_count)" --level warning >/dev/null 2>&1 || true
        echo "layout-3col: a aba precisa ter exatamente 3 panes (tem $pane_count)" >&2
        exit 0
    fi

    # Verifica 3 colunas verticais adjacentes de altura total
    is_3col=$(jq -r '
        .result.layout as $l
        | ($l.panes | sort_by(.rect.x)) as $p
        | ($p[0].rect.height == $l.area.height)
          and ($p[1].rect.height == $l.area.height)
          and ($p[2].rect.height == $l.area.height)
          and (($p[0].rect.x + $p[0].rect.width) == $p[1].rect.x)
          and (($p[1].rect.x + $p[1].rect.width) == $p[2].rect.x)
    ' <<< "$layout_json" 2>/dev/null || echo false)

    if [[ "$is_3col" != "true" ]]; then
        herdr notification send "layout-3col" "Layout atual não tem 3 colunas verticais" --level warning >/dev/null 2>&1 || true
        echo "layout-3col: layout atual não tem 3 colunas verticais" >&2
        exit 0
    fi

    mapfile -t ordered_panes < <(jq -r '.result.layout.panes | sort_by(.rect.x) | .[].pane_id' <<< "$layout_json")
    total_width=$(jq -r '.result.layout.area.width // 0' <<< "$layout_json")
    p0_id="${ordered_panes[0]}"
    p2_id="${ordered_panes[2]}"

    if (( total_width > 0 )); then
        side_ratio=$(awk -v s="$side" 'BEGIN { printf "%.6f", s / 100 }')
        inner_side_ratio=$(awk -v s="$side" 'BEGIN { printf "%.6f", s / (100 - s) }')
        inner_x=$(jq -r --argjson tw "$total_width" '[.result.layout.splits[] | select(.rect.width < $tw)] | .[0].rect.x // 0' <<< "$layout_json")

        p0_width=$(jq -r --arg id "$p0_id" '.result.layout.panes[] | select(.pane_id == $id) | .rect.width' <<< "$layout_json")
        p2_width=$(jq -r --arg id "$p2_id" '.result.layout.panes[] | select(.pane_id == $id) | .rect.width' <<< "$layout_json")

        if (( inner_x > 0 )); then
            # Árvore [p0 | [p1 | p2]]: ajusta split raiz em p0 primeiro
            resize_to_ratio "$p0_id" "$p0_width" "$total_width" "$side_ratio" right left
            layout_json=$(herdr pane layout 2>/dev/null || true)
            p0_width=$(jq -r --arg id "$p0_id" '.result.layout.panes[] | select(.pane_id == $id) | .rect.width' <<< "$layout_json")
            p2_width=$(jq -r --arg id "$p2_id" '.result.layout.panes[] | select(.pane_id == $id) | .rect.width' <<< "$layout_json")
            resize_to_ratio "$p2_id" "$p2_width" "$(( total_width - p0_width ))" "$inner_side_ratio" left right
        else
            # Árvore [[p0 | p1] | p2]: ajusta split raiz em p2 primeiro
            resize_to_ratio "$p2_id" "$p2_width" "$total_width" "$side_ratio" left right
            layout_json=$(herdr pane layout 2>/dev/null || true)
            p0_width=$(jq -r --arg id "$p0_id" '.result.layout.panes[] | select(.pane_id == $id) | .rect.width' <<< "$layout_json")
            p2_width=$(jq -r --arg id "$p2_id" '.result.layout.panes[] | select(.pane_id == $id) | .rect.width' <<< "$layout_json")
            resize_to_ratio "$p0_id" "$p0_width" "$(( total_width - p2_width ))" "$inner_side_ratio" right left
        fi
    fi

    # Foca no pane central (vizinho à direita de p0)
    herdr pane focus --pane "$p0_id" --direction right >/dev/null 2>&1 || true
    ;;
*)
    echo "uso: $0 new|apply [side_percent]" >&2
    exit 1
    ;;
esac
