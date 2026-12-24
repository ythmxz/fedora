#!/usr/bin/env bash
# ==============================================================================
# lib/ui.sh — Interface de terminal com checklist dinâmica e logging
# ==============================================================================

# Evita múltiplos sources
if [[ -n "${_LIB_UI_LOADED:-}" ]]; then
    return 0
fi
_LIB_UI_LOADED=1

VERBOSE="${VERBOSE:-0}"
STEP_LINES=0
CURRENT_STEP_NUM=""
CURRENT_STEP_TITLE=""
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/fedora-setup"
LOG_FILE=""
POST_NOTES=()
WARNINGS_COUNT=0

ui_init() {
    mkdir -p "$STATE_DIR"
    LOG_FILE="$STATE_DIR/setup-$(date +%Y%m%d-%H%M%S).log"
    touch "$LOG_FILE"

    if [[ -t 1 ]] && [[ "$VERBOSE" -eq 0 ]]; then
        IS_TTY=1
    else
        IS_TTY=0
    fi

    if [[ -t 1 ]] && [[ -z "${NO_COLOR:-}" ]]; then
        C_RESET=$'\033[0m'
        C_BOLD=$'\033[1m'
        C_DIM=$'\033[2m'
        C_RED=$'\033[31m'
        C_GREEN=$'\033[32m'
        C_YELLOW=$'\033[33m'
        C_CYAN=$'\033[36m'
    else
        C_RESET=""
        C_BOLD=""
        C_DIM=""
        C_RED=""
        C_GREEN=""
        C_YELLOW=""
        C_CYAN=""
    fi
}

ui_log() {
    printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >> "$LOG_FILE"
}

ui_banner() {
    local profile_label="$1"
    local fedora_ver
    fedora_ver="$(rpm -E %fedora 2>/dev/null || echo "?")"

    echo ""
    printf '%s==============================================================================%s\n' "$C_CYAN" "$C_RESET"
    printf '%s  Fedora Setup%s %s(Fedora %s | Perfil: %s)%s\n' \
        "$C_BOLD" "$C_RESET" "$C_DIM" "$fedora_ver" "$profile_label" "$C_RESET"
    printf '%s  Log: %s%s\n' "$C_DIM" "$LOG_FILE" "$C_RESET"
    printf '%s==============================================================================%s\n' "$C_CYAN" "$C_RESET"
    echo ""
    ui_log "Iniciando Fedora Setup | Fedora $fedora_ver | Perfil: $profile_label"
}

step_start() {
    local num="$1"
    local title="$2"

    CURRENT_STEP_NUM="$num"
    CURRENT_STEP_TITLE="$title"
    STEP_LINES=1

    printf '%s[•••]%s %sEtapa %s — %s%s\n' \
        "$C_CYAN$C_BOLD" "$C_RESET" "$C_BOLD" "$num" "$title" "$C_RESET"

    {
        echo ""
        echo "=============================================================================="
        echo "ETAPA $num — $title ($(date '+%Y-%m-%d %H:%M:%S'))"
        echo "=============================================================================="
    } >> "$LOG_FILE"
}

step_done() {
    local num="$1"
    local title="$2"

    if [[ "$IS_TTY" -eq 1 ]]; then
        local i
        for ((i = 0; i < STEP_LINES; i++)); do
            printf '\033[1A\033[2K'
        done
    fi

    printf '%s[ OK ]%s Etapa %s — %s\n' \
        "$C_GREEN$C_BOLD" "$C_RESET" "$num" "$title"

    ui_log "Etapa $num concluída com sucesso."
    STEP_LINES=0
}

step_fail_banner() {
    local num="$1"
    local title="$2"
    local profile="$3"

    echo ""
    printf '%s[ERRO]%s Falha na Etapa %s — %s\n' "$C_RED$C_BOLD" "$C_RESET" "$num" "$title"
    printf '%s       Log completo:%s %s\n' "$C_DIM" "$C_RESET" "$LOG_FILE"
    printf '%s       Para retomar:%s ./setup.sh --%s --from %s\n' \
        "$C_DIM" "$C_RESET" "$profile" "$((10#$num))"
    printf '%s       Ou simplesmente:%s ./setup.sh --resume\n' "$C_DIM" "$C_RESET"
    echo ""
}

# Executa uma subtarefa com feedback visual limpo e log isolado para diagnóstico.
# A tarefa roda em um subshell com `set -e`, então QUALQUER comando que falhar
# dentro da função interrompe a tarefa (e não só o último comando).
# Uso: run_task "Descrição" comando [args...]
#        -> em caso de falha, exibe o banner de erro e encerra o setup (retomável com --resume)
#      run_task_soft "Descrição" comando [args...]
#        -> nunca encerra o setup; retorna o código para o caller decidir (exit >= 2 = aviso)
# IMPORTANTE: chame run_task_soft como comando isolado e leia $? na linha seguinte
# (não use `run_task_soft ... || rc=$?`, pois o bash ignora `set -e` nesse contexto).
_run_task_impl() {
    local soft_mode="$1"
    local label="$2"
    shift 2

    local errexit_was=0
    [[ "$-" == *e* ]] && errexit_was=1

    local tmp_log
    tmp_log="$(mktemp "${TMPDIR:-/tmp}/fedora-setup-task.XXXXXX")"

    ui_log "TASK INÍCIO: $label"

    local rc
    set +e
    if [[ "$VERBOSE" -eq 1 ]]; then
        printf '  %s➜%s %s\n' "$C_CYAN" "$C_RESET" "$label"
        STEP_LINES=$((STEP_LINES + 1))

        ( set -e; "$@" ) 2>&1 | tee "$tmp_log"
        rc=${PIPESTATUS[0]}
    else
        if [[ "$IS_TTY" -eq 1 ]]; then
            printf '  %s➜%s %s' "$C_CYAN" "$C_RESET" "$label"
        fi

        ( set -e; "$@" ) >"$tmp_log" 2>&1
        rc=$?
    fi
    (( errexit_was )) && set -e

    cat "$tmp_log" >> "$LOG_FILE"

    if [[ "$rc" -eq 0 ]]; then
        ui_log "TASK OK: $label"
        if [[ "$VERBOSE" -eq 0 ]]; then
            if [[ "$IS_TTY" -eq 1 ]]; then
                printf '\r\033[2K'
            fi
            printf '  %s✓%s %s\n' "$C_GREEN" "$C_RESET" "$label"
            STEP_LINES=$((STEP_LINES + 1))
        fi
        rm -f "$tmp_log"
        return 0
    elif [[ "$soft_mode" -eq 1 && "$rc" -ge 2 ]]; then
        ui_log "TASK AVISO (exit $rc): $label"
        if [[ "$VERBOSE" -eq 0 && "$IS_TTY" -eq 1 ]]; then
            printf '\r\033[2K'
        fi
        rm -f "$tmp_log"
        return "$rc"
    else
        ui_log "TASK FALHOU (exit $rc): $label"
        if [[ "$VERBOSE" -eq 0 ]]; then
            if [[ "$IS_TTY" -eq 1 ]]; then
                printf '\r\033[2K'
            fi
            printf '  %s✗%s %s %s(código %d)%s\n' "$C_RED" "$C_RESET" "$label" "$C_DIM" "$rc" "$C_RESET"
            STEP_LINES=$((STEP_LINES + 1))

            if [[ -s "$tmp_log" ]]; then
                printf '    %sÚltimas linhas da saída:%s\n' "$C_DIM" "$C_RESET"
                tail -n 30 "$tmp_log" | while IFS= read -r line; do
                    printf '    %s│%s %s\n' "$C_RED" "$C_RESET" "$line"
                done
            fi
        fi
        rm -f "$tmp_log"

        # Falha "dura": interrompe o setup imediatamente na etapa atual
        if [[ "$soft_mode" -eq 0 ]]; then
            step_fail_banner "$CURRENT_STEP_NUM" "$CURRENT_STEP_TITLE" "$PROFILE"
            exit "$rc"
        fi
        return "$rc"
    fi
}

run_task() {
    _run_task_impl 0 "$@"
}

run_task_soft() {
    _run_task_impl 1 "$@"
}

skip_task() {
    local label="$1"
    local reason="${2:-pulado}"

    printf '  %s⊘%s %s %s(%s)%s\n' "$C_YELLOW" "$C_RESET" "$label" "$C_DIM" "$reason" "$C_RESET"
    STEP_LINES=$((STEP_LINES + 1))
    ui_log "TASK PULADA: $label ($reason)"
}

warn_task() {
    local label="$1"
    local detail="$2"

    printf '  %s⚠%s %s %s— %s%s\n' "$C_YELLOW" "$C_RESET" "$label" "$C_DIM" "$detail" "$C_RESET"
    STEP_LINES=$((STEP_LINES + 1))
    WARNINGS_COUNT=$((WARNINGS_COUNT + 1))
    ui_log "AVISO: $label — $detail"
    add_post_note "Aviso ($label): $detail"
}

add_post_note() {
    POST_NOTES+=("$1")
}

ui_summary() {
    echo ""
    printf '%s==============================================================================%s\n' "$C_GREEN" "$C_RESET"
    printf '%s  Configuração concluída com sucesso!%s\n' "$C_GREEN$C_BOLD" "$C_RESET"
    printf '%s  Recomenda-se reiniciar o sistema para aplicar todas as mudanças (grupos, GRUB e shell).%s\n' "$C_DIM" "$C_RESET"

    if [[ "${#POST_NOTES[@]}" -gt 0 ]]; then
        echo ""
        printf '%s  Observações e próximos passos:%s\n' "$C_BOLD" "$C_RESET"
        local note
        for note in "${POST_NOTES[@]}"; do
            printf '    • %s\n' "$note"
        done
    fi

    echo ""
    printf '%s  Log completo salvo em: %s%s\n' "$C_DIM" "$LOG_FILE" "$C_RESET"
    printf '%s==============================================================================%s\n' "$C_GREEN" "$C_RESET"
    echo ""
}
