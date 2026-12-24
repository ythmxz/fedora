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
CURRENT_TASK_PID=""
CURRENT_TMP_LOG=""
INHIBIT_PID=""
CURSOR_HIDDEN=0
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/fedora-setup"
LOG_FILE=""
POST_NOTES=()
WARNINGS_COUNT=0

ui_clear_screen() {
    if [[ -t 1 ]]; then
        printf '\033[2J\033[H'
    fi
}

_ui_term_cols() {
    local cols
    cols="$(tput cols 2>/dev/null || echo "${COLUMNS:-80}")"
    if [[ ! "$cols" =~ ^[0-9]+$ ]] || [[ "$cols" -lt 20 ]]; then
        cols=80
    fi
    printf '%s\n' "$cols"
}

_ui_add_step_lines() {
    local text="$1"
    local cols rows
    cols="$(_ui_term_cols)"
    rows=$(( (${#text} + cols - 1) / cols ))
    (( rows < 1 )) && rows=1
    STEP_LINES=$((STEP_LINES + rows))
}

_ui_hide_cursor() {
    if [[ "$IS_TTY" -eq 1 && "$CURSOR_HIDDEN" -eq 0 ]]; then
        printf '\033[?25l'
        CURSOR_HIDDEN=1
    fi
}

_ui_show_cursor() {
    if [[ "$CURSOR_HIDDEN" -eq 1 ]]; then
        printf '\033[?25h'
        CURSOR_HIDDEN=0
    fi
}

ui_cleanup() {
    if [[ -n "${CURRENT_TASK_PID:-}" ]]; then
        pkill -P "$CURRENT_TASK_PID" 2>/dev/null || true
        kill "$CURRENT_TASK_PID" 2>/dev/null || true
        CURRENT_TASK_PID=""
    fi
    if [[ -n "${CURRENT_TMP_LOG:-}" ]]; then
        rm -f "$CURRENT_TMP_LOG"
        CURRENT_TMP_LOG=""
    fi
    _ui_show_cursor
    if [[ -n "${INHIBIT_PID:-}" ]]; then
        kill "$INHIBIT_PID" 2>/dev/null || true
        INHIBIT_PID=""
    fi
}

_ui_handle_signal() {
    local sig="$1"
    local was_running=0
    [[ -n "${CURRENT_TASK_PID:-}" ]] && was_running=1

    ui_cleanup
    if [[ -n "${SUDO_KEEP_ALIVE_PID:-}" ]]; then
        kill "$SUDO_KEEP_ALIVE_PID" 2>/dev/null || true
        SUDO_KEEP_ALIVE_PID=""
    fi
    if [[ "$was_running" -eq 1 && "$IS_TTY" -eq 1 ]]; then
        printf '\n'
    fi
    ui_log "Execução interrompida por sinal ($sig)."
    if [[ "$sig" == "INT" ]]; then
        exit 130
    fi
    exit 143
}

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

    trap '_ui_handle_signal INT' INT
    trap '_ui_handle_signal TERM' TERM

    if [[ -t 1 ]]; then
        # Evita blanking/powersave no console de texto (tty) e suspensão ociosa no systemd
        if [[ "${TERM:-}" == "linux" ]] && command -v setterm &>/dev/null; then
            setterm --blank=0 --powersave=off 2>/dev/null || true
        fi
        if command -v systemd-inhibit &>/dev/null && systemd-inhibit --what=idle:sleep true >/dev/null 2>&1; then
            systemd-inhibit --what=idle:sleep --who="fedora-setup" \
                --why="Configuração do Fedora em andamento" sleep infinity >/dev/null 2>&1 &
            INHIBIT_PID=$!
        fi
    fi
}

ui_log() {
    printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >> "$LOG_FILE"
}

ui_banner() {
    local profile_label="$1"
    local extra_info="${2:-}"
    local fedora_ver
    fedora_ver="$(rpm -E %fedora 2>/dev/null || echo "?")"

    ui_clear_screen
    echo ""
    printf '%s==============================================================================%s\n' "$C_CYAN" "$C_RESET"
    printf '%s  Fedora Setup%s %s(Fedora %s | Perfil: %s%s)%s\n' \
        "$C_BOLD" "$C_RESET" "$C_DIM" "$fedora_ver" "$profile_label" \
        "${extra_info:+ | $extra_info}" "$C_RESET"
    printf '%s  Log: %s%s\n' "$C_DIM" "$LOG_FILE" "$C_RESET"
    printf '%s==============================================================================%s\n' "$C_CYAN" "$C_RESET"
    echo ""
    ui_log "Iniciando Fedora Setup | Fedora $fedora_ver | Perfil: $profile_label${extra_info:+ | $extra_info}"
}

step_start() {
    local num="$1"
    local title="$2"

    CURRENT_STEP_NUM="$num"
    CURRENT_STEP_TITLE="$title"
    STEP_LINES=0
    _ui_add_step_lines "[•••] Etapa $num — $title"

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
        _ui_add_step_lines "  ➜ $label"

        ( set -e; "$@" ) 2>&1 | tee "$tmp_log"
        rc=${PIPESTATUS[0]}
    elif [[ "$IS_TTY" -eq 1 ]]; then
        local frames
        if [[ "${TERM:-}" == "linux" ]]; then
            frames=('|' '/' '-' '\')
        else
            frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
        fi

        CURRENT_TMP_LOG="$tmp_log"
        ( set -e; "$@" ) </dev/null >"$tmp_log" 2>&1 &
        CURRENT_TASK_PID=$!

        local start_ts=$SECONDS
        local idx=0
        _ui_hide_cursor
        while kill -0 "$CURRENT_TASK_PID" 2>/dev/null; do
            local elapsed=$((SECONDS - start_ts))
            local timer cols max_label display_label
            printf -v timer '(%02d:%02d)' $((elapsed / 60)) $((elapsed % 60))
            cols="$(_ui_term_cols)"
            max_label=$((cols - 4 - ${#timer} - 2))
            display_label="$label"
            if [[ "$max_label" -ge 8 && "${#label}" -gt "$max_label" ]]; then
                display_label="${label:0:$((max_label - 3))}..."
            fi
            printf '\r\033[2K  %s%s%s %s %s%s%s' \
                "$C_CYAN" "${frames[$idx]}" "$C_RESET" \
                "$display_label" \
                "$C_DIM" "$timer" "$C_RESET"
            idx=$(( (idx + 1) % ${#frames[@]} ))
            sleep 0.2 || break
        done
        wait "$CURRENT_TASK_PID"
        rc=$?
        CURRENT_TASK_PID=""
        CURRENT_TMP_LOG=""
        _ui_show_cursor
    else
        ( set -e; "$@" ) </dev/null >"$tmp_log" 2>&1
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
            _ui_add_step_lines "  ✓ $label"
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
            _ui_add_step_lines "  ✗ $label (código $rc)"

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
    _ui_add_step_lines "  ⊘ $label ($reason)"
    ui_log "TASK PULADA: $label ($reason)"
}

warn_task() {
    local label="$1"
    local detail="$2"

    printf '  %s⚠%s %s %s— %s%s\n' "$C_YELLOW" "$C_RESET" "$label" "$C_DIM" "$detail" "$C_RESET"
    _ui_add_step_lines "  ⚠ $label — $detail"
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
