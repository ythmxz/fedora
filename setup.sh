#!/usr/bin/env bash
# ==============================================================================
# Fedora Setup — Orquestrador Modular (PC & Notebook, 100% AMD)
# ==============================================================================

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Carrega bibliotecas compartilhadas
# shellcheck source=lib/ui.sh
source "$SCRIPT_DIR/lib/ui.sh"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

# Carrega todas as etapas numeradas em ordem
STEP_NUMS=()
for step_file in "$SCRIPT_DIR"/steps/[0-9][0-9]-*.sh; do
    [[ -f "$step_file" ]] || continue
    # shellcheck disable=SC1090
    source "$step_file"
    step_base="$(basename "$step_file")"
    STEP_NUMS+=("${step_base%%-*}")
done

get_step_title() {
    local num="$1"
    local var_name="STEP_${num}_TITLE"
    printf '%s\n' "${!var_name:-Etapa $num}"
}

normalize_step_num() {
    local raw="$1"
    if [[ ! "$raw" =~ ^[0-9]+$ ]]; then
        echo "Erro: número de etapa inválido: '$raw'" >&2
        exit 1
    fi
    printf '%02d\n' "$((10#$raw))"
}

show_help() {
    cat <<'EOF'
Uso: ./setup.sh [opções]

Perfis de máquina:
  --pc               Ativa recursos exclusivos do PC (YARG, CHM, davincibox)
  --notebook, --nb   Perfil padrão para notebook

Controle de execução:
  --from <N>         Executa a partir da etapa N até o final (ex.: --from 4)
  --only <LISTA>     Executa apenas as etapas informadas (ex.: --only 5 ou --only 3,5,8)
  --resume           Retoma automaticamente da última etapa que falhou
  --list             Lista todas as etapas disponíveis e sai
  -v, --verbose      Exibe toda a saída dos comandos no terminal em tempo real
  -h, --help         Exibe esta ajuda

Exemplos:
  ./setup.sh --pc
  ./setup.sh --notebook
  ./setup.sh --pc --from 6
  ./setup.sh --only 5
  ./setup.sh --resume
EOF
}

list_steps() {
    echo "Etapas disponíveis:"
    local num
    for num in "${STEP_NUMS[@]}"; do
        printf '  %s — %s\n' "$num" "$(get_step_title "$num")"
    done
}

# Parsing de argumentos
PROFILE=""
PROFILE_EXPLICIT=0
FROM_STEP=""
ONLY_STEPS=()
RESUME=0
ACTION="run"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --pc)
            PROFILE="pc"
            PROFILE_EXPLICIT=1
            shift
            ;;
        --notebook|--nb)
            PROFILE="notebook"
            PROFILE_EXPLICIT=1
            shift
            ;;
        --from)
            if [[ -z "${2:-}" ]]; then
                echo "Erro: --from requer o número da etapa." >&2
                exit 1
            fi
            FROM_STEP="$(normalize_step_num "$2")"
            shift 2
            ;;
        --only)
            if [[ -z "${2:-}" ]]; then
                echo "Erro: --only requer uma etapa ou lista separada por vírgula." >&2
                exit 1
            fi
            IFS=',' read -r -a _raw_only <<< "$2"
            for _item in "${_raw_only[@]}"; do
                ONLY_STEPS+=("$(normalize_step_num "$_item")")
            done
            shift 2
            ;;
        --resume)
            RESUME=1
            shift
            ;;
        --list)
            ACTION="list"
            shift
            ;;
        -v|--verbose)
            VERBOSE=1
            shift
            ;;
        -h|--help)
            ACTION="help"
            shift
            ;;
        *)
            echo "Erro: opção desconhecida '$1'. Use --help para ver as opções." >&2
            exit 1
            ;;
    esac
done

case "$ACTION" in
    help)
        show_help
        exit 0
        ;;
    list)
        list_steps
        exit 0
        ;;
esac

if [[ -n "$FROM_STEP" && "${#ONLY_STEPS[@]}" -gt 0 ]]; then
    echo "Erro: não combine --from com --only." >&2
    exit 1
fi

require_non_root

ui_clear_screen

# Retomada de estado salvo
if [[ "$RESUME" -eq 1 ]]; then
    if load_state && [[ -n "${LAST_FAILED_STEP:-}" ]]; then
        FROM_STEP="$LAST_FAILED_STEP"
        if [[ "$PROFILE_EXPLICIT" -eq 0 && -n "${LAST_PROFILE:-}" ]]; then
            PROFILE="$LAST_PROFILE"
            PROFILE_EXPLICIT=1
        fi
        echo "==> Retomando a partir da Etapa $FROM_STEP (perfil: $PROFILE)..."
    else
        echo "Nenhum estado pendente encontrado. Iniciando da Etapa 01."
    fi
fi

# Seleção de perfil caso não informado por flag
if [[ -z "$PROFILE" ]]; then
    if [[ -t 0 ]]; then
        echo "Selecione o perfil desta máquina:"
        echo "  1) Notebook (padrão)"
        echo "  2) PC (inclui YARG, Clone Hero Chart Manager e davincibox)"
        read -r -p "Opção [1]: " choice
        case "$choice" in
            2|pc|PC) PROFILE="pc" ;;
            *) PROFILE="notebook" ;;
        esac
    else
        PROFILE="notebook"
    fi
fi

# Monta fila final de etapas a executar
SELECTED_STEPS=()
if [[ "${#ONLY_STEPS[@]}" -gt 0 ]]; then
    for req in "${ONLY_STEPS[@]}"; do
        found=0
        for num in "${STEP_NUMS[@]}"; do
            if [[ "$num" == "$req" ]]; then
                SELECTED_STEPS+=("$num")
                found=1
                break
            fi
        done
        if [[ "$found" -eq 0 ]]; then
            echo "Erro: etapa '$req' não existe. Use --list para ver as etapas." >&2
            exit 1
        fi
    done
else
    start_int=1
    if [[ -n "$FROM_STEP" ]]; then
        start_int=$((10#$FROM_STEP))
    fi
    for num in "${STEP_NUMS[@]}"; do
        if [[ $((10#$num)) -ge "$start_int" ]]; then
            SELECTED_STEPS+=("$num")
        fi
    done
    if [[ "${#SELECTED_STEPS[@]}" -eq 0 ]]; then
        echo "Erro: nenhuma etapa encontrada a partir de '$FROM_STEP'." >&2
        exit 1
    fi
fi

init_sudo_keepalive
ui_init

banner_scope=""
if [[ -n "$FROM_STEP" ]]; then
    banner_scope="A partir da Etapa $FROM_STEP"
elif [[ "${#ONLY_STEPS[@]}" -gt 0 ]]; then
    banner_scope="Etapas: ${SELECTED_STEPS[*]}"
fi

if is_pc; then
    ui_banner "PC" "$banner_scope"
else
    ui_banner "Notebook" "$banner_scope"
fi

# Execução sequencial das etapas selecionadas
for num in "${SELECTED_STEPS[@]}"; do
    title="$(get_step_title "$num")"
    save_state "$num"
    step_start "$num" "$title"

    # Executa a etapa fora de contexto condicional (if/||) para que o `set -e`
    # dos subshells de cada tarefa funcione (o bash o ignora dentro de `if`).
    set +e
    "step_${num}_run"
    rc=$?
    set -e

    if [[ "$rc" -eq 0 ]]; then
        step_done "$num" "$title"
    else
        step_fail_banner "$num" "$title" "$PROFILE"
        exit "$rc"
    fi
done

if [[ "${#ONLY_STEPS[@]}" -eq 0 ]]; then
    clear_state
fi

ui_summary
