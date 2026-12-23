#!/usr/bin/env bash
# ==============================================================================
# lib/common.sh — Funções utilitárias compartilhadas entre as etapas
# ==============================================================================

if [[ -n "${_LIB_COMMON_LOADED:-}" ]]; then
    return 0
fi
_LIB_COMMON_LOADED=1

PROFILE="${PROFILE:-notebook}"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/fedora-setup/state.env"
SUDO_KEEP_ALIVE_PID=""

is_pc() {
    [[ "$PROFILE" == "pc" ]]
}

is_notebook() {
    [[ "$PROFILE" == "notebook" ]]
}

require_non_root() {
    if [[ "$EUID" -eq 0 ]]; then
        echo "Erro: Não execute este script como root ou sudo!" >&2
        echo "Execute como usuário normal: ./setup.sh [--pc | --notebook]" >&2
        exit 1
    fi
}

init_sudo_keepalive() {
    echo "==> Solicitando credenciais sudo..."
    sudo -v

    while true; do
        sudo -n true
        sleep 60
        kill -0 "$$" || exit
    done 2>/dev/null &
    SUDO_KEEP_ALIVE_PID=$!
    trap 'kill "$SUDO_KEEP_ALIVE_PID" 2>/dev/null || true' EXIT
}

save_state() {
    local step_num="$1"
    mkdir -p "$(dirname "$STATE_FILE")"
    cat > "$STATE_FILE" <<EOF
LAST_FAILED_STEP="$step_num"
LAST_PROFILE="$PROFILE"
EOF
}

clear_state() {
    rm -f "$STATE_FILE"
}

load_state() {
    if [[ -f "$STATE_FILE" ]]; then
        # shellcheck disable=SC1090
        source "$STATE_FILE"
        return 0
    fi
    return 1
}

# Busca a URL de download de um asset na última release do GitHub usando jq (com fallback)
# Uso: github_latest_asset_url "owner/repo" 'regex_do_nome' ['regex_de_exclusao']
github_latest_asset_url() {
    local repo="$1"
    local include_regex="$2"
    local exclude_regex="${3:-}"
    local api_url="https://api.github.com/repos/${repo}/releases/latest"
    local json=""
    local auth_args=()

    if [[ -n "${GITHUB_TOKEN:-}" ]]; then
        auth_args=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
    fi

    json="$(curl -fsSL -H "Accept: application/vnd.github+json" "${auth_args[@]}" "$api_url" 2>/dev/null || true)"
    if [[ -z "$json" ]]; then
        return 1
    fi

    local url=""
    if command -v jq &>/dev/null; then
        if [[ -n "$exclude_regex" ]]; then
            url="$(printf '%s' "$json" | jq -r \
                --arg inc "$include_regex" \
                --arg exc "$exclude_regex" \
                '.assets[]? | select((.name | test($inc)) and (.name | test($exc) | not)) | .browser_download_url' \
                | head -n 1)"
        else
            url="$(printf '%s' "$json" | jq -r \
                --arg inc "$include_regex" \
                '.assets[]? | select(.name | test($inc)) | .browser_download_url' \
                | head -n 1)"
        fi
    else
        url="$(printf '%s' "$json" \
            | grep -Eo '"browser_download_url": *"[^"]+"' \
            | cut -d '"' -f 4 \
            | grep -E "$include_regex" \
            | { if [[ -n "$exclude_regex" ]]; then grep -Ev "$exclude_regex"; else cat; fi; } \
            | head -n 1 || true)"
    fi

    if [[ -n "$url" && "$url" != "null" ]]; then
        printf '%s\n' "$url"
        return 0
    fi
    return 1
}

# Atualiza ou adiciona uma variável em /etc/default/grub preservando o restante
set_grub_var() {
    local key="$1"
    local value="$2"
    local grub_file="/etc/default/grub"

    if [[ ! -f "$grub_file" ]]; then
        echo "${key}=${value}" | sudo tee "$grub_file" > /dev/null
        return 0
    fi

    if sudo grep -qE "^#?${key}=" "$grub_file"; then
        sudo sed -i -E "s|^#?${key}=.*|${key}=${value}|" "$grub_file"
    else
        echo "${key}=${value}" | sudo tee -a "$grub_file" > /dev/null
    fi
}
