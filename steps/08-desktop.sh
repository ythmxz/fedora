#!/usr/bin/env bash
# ==============================================================================
# Etapa 08 — Ambiente Desktop (Dux), DotFiles (GNU Stow) e Limpeza Final
# ==============================================================================

STEP_08_TITLE="Ambiente Desktop (Dux), DotFiles e Limpeza"

ENABLE_DOTFILES=0
DOTFILES_REPO="https://github.com/ythmxz/dot-files.git"
DOTFILES_DIR="$HOME/DotFiles"

# ------------------------------------------------------------------------------
# PLUGINS OPCIONAIS DO DUX (DMS)
# Liste os IDs retornados por `dms plugins list` (ou `dms plugins browse`).
# Falhas aqui geram apenas aviso e não interrompem o setup.
# ------------------------------------------------------------------------------
DMS_PLUGINS=(
    "calculator"
    "cavaVisualizer"
    "dankActions"
    "dankDesktopWeather"
    "dankGifSearch"
    "dankHooks"
    "dankKDEConnect"
    "dankLauncherKeys"
    "dankNotepadModule"
    "dankPomodoroTimer"
    "dankStickerSearch"
    "duxForge"
)

_step_08_install_dux() {
    # Garante que pacotes legados do Fedora não conflitem com dms/dms-cli/dux-search do COPR
    if rpm -q DankMaterialShell &>/dev/null; then
        sudo dnf remove -y DankMaterialShell
    fi
    if rpm -q danksearch &>/dev/null; then
        sudo dnf remove -y danksearch
    fi

    # Instala o Dux Modular Shell (DMS) com Niri e Ghostty + todas as features
    # (o próprio instalador já configura e habilita o dms.service)
    curl -fsSL https://install.duxlabs.dev | sh -s -- -c niri -t ghostty --all-features -y
}

_step_08_install_dux_edit() {
    # dux-edit ainda não faz parte do --all-features; vem do COPR duxlabs/dux-repo
    sudo dnf copr enable -y duxlabs/dux-repo
    sudo dnf install -y dux-edit
}

_step_08_install_dms_plugins() {
    if ! command -v dms &>/dev/null; then
        return 2
    fi

    local failed=()
    local plugin
    for plugin in "${DMS_PLUGINS[@]}"; do
        if ! dms plugins install "$plugin"; then
            failed+=("$plugin")
        fi
    done

    if [[ "${#failed[@]}" -gt 0 ]]; then
        echo "Plugins do DMS que falharam: ${failed[*]}" >&2
        return 3
    fi
}

_step_08_sync_dotfiles() {
    if [[ -d "$DOTFILES_DIR/.git" ]]; then
        git -C "$DOTFILES_DIR" pull --ff-only || return 2
    else
        mkdir -p "$(dirname "$DOTFILES_DIR")"
        # GIT_TERMINAL_PROMPT=0 evita travar esperando credenciais caso o repo esteja privado
        if ! GIT_TERMINAL_PROMPT=0 git clone "$DOTFILES_REPO" "$DOTFILES_DIR"; then
            return 2
        fi
    fi

    # O repositório usa layout flat (aplicado com `stow .`).
    # Antes do stow, faz backup de arquivos reais que conflitem com os links do repo,
    # ignorando os mesmos padrões ignorados por padrão pelo GNU Stow (.git, README.*, LICENSE.*).
    local backup_dir="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"
    local rel_file
    while IFS= read -r -d '' rel_file; do
        rel_file="${rel_file#./}"
        case "$rel_file" in
            .git|.git/*|.gitignore|.gitmodules|README*|LICENSE*|COPYING) continue ;;
        esac
        local target="$HOME/$rel_file"
        if [[ -e "$target" && ! -L "$target" ]]; then
            mkdir -p "$backup_dir/$(dirname "$rel_file")"
            mv "$target" "$backup_dir/$rel_file"
        fi
    done < <(cd "$DOTFILES_DIR" && find . -mindepth 1 \( -type f -o -type l \) -print0)

    # --no-folding mantém diretórios reais em ~/.config/* para que arquivos gerados
    # pelo matugen/dms/zed/ghostty não poluam o repositório Git do DotFiles.
    stow --no-folding -d "$DOTFILES_DIR" -t "$HOME" --restow .
}

_step_08_fastfetch_fallback() {
    # Só gera config padrão do Fastfetch se o DotFiles não tiver trazido uma
    if command -v fastfetch &>/dev/null && [[ ! -e "$HOME/.config/fastfetch/config.jsonc" ]]; then
        true | fastfetch --gen-config
    fi
}

_step_08_cleanup() {
    sudo dnf autoremove -y
    sudo dnf clean all
}

step_08_run() {
    run_task "Instalando Dux (Niri + Ghostty + --all-features)" _step_08_install_dux
    run_task "Instalando dux-edit (duxlabs/dux-repo)" _step_08_install_dux_edit

    if [[ "${#DMS_PLUGINS[@]}" -gt 0 ]]; then
        local plug_rc
        run_task_soft "Instalando plugins opcionais do DMS (${DMS_PLUGINS[*]})" _step_08_install_dms_plugins
        plug_rc=$?
        if [[ "$plug_rc" -eq 2 ]]; then
            warn_task "Plugins DMS" "Comando 'dms' não encontrado; instale os plugins manualmente depois."
        elif [[ "$plug_rc" -eq 3 ]]; then
            warn_task "Plugins DMS" "Um ou mais plugins do DMS falharam ao instalar (veja o log)."
        elif [[ "$plug_rc" -ne 0 ]]; then
            warn_task "Plugins DMS" "Erro inesperado ao instalar plugins do DMS (continuando setup)."
        fi
    else
        skip_task "Plugins opcionais do DMS" "nenhum listado ainda em DMS_PLUGINS"
    fi

    if [[ "$ENABLE_DOTFILES" -eq 1 ]]; then
        local df_rc
        run_task_soft "Sincronizando e aplicando DotFiles com GNU Stow" _step_08_sync_dotfiles
        df_rc=$?
        if [[ "$df_rc" -eq 2 ]]; then
            warn_task "DotFiles" "Não foi possível clonar/atualizar $DOTFILES_REPO (verifique se já está público) e rode './setup.sh --only 8'."
        elif [[ "$df_rc" -ne 0 ]]; then
            return "$df_rc"
        fi
    else
        skip_task "Sincronizando e aplicando DotFiles com GNU Stow" "desativado temporariamente"
    fi

    run_task "Verificando configuração inicial do Fastfetch" _step_08_fastfetch_fallback
    run_task "Limpando pacotes órfãos e cache do DNF" _step_08_cleanup

    add_post_note "DMS: após reiniciar, rode 'dms doctor' para validar o ambiente."
}
