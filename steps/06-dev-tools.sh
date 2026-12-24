#!/usr/bin/env bash
# ==============================================================================
# Etapa 06 — Ferramentas de Desenvolvimento (User-level) e davincibox (PC)
# ==============================================================================

STEP_06_TITLE="Ferramentas de Desenvolvimento"

_step_06_rust() {
    if ! command -v rustup &>/dev/null; then
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
    fi
}

_step_06_starship() {
    curl -sS https://starship.rs/install.sh | sh -s -- --yes
    export PATH="/usr/local/bin:$HOME/.local/bin:$PATH"

    # Gera preset Pure com símbolo lambda (λ) apenas se ainda não houver config
    # (o DotFiles via stow poderá substituir/assumir isso na Etapa 08).
    mkdir -p "$HOME/.config"
    if [[ ! -f "$HOME/.config/starship.toml" ]]; then
        starship preset pure-preset -o "$HOME/.config/starship.toml"
        # Substitui a seta padrão (❯) do preset Pure pelo símbolo lambda (λ)
        sed -i 's/❯/λ/g' "$HOME/.config/starship.toml"
    fi
}

_step_06_zed() {
    curl -f https://zed.dev/install.sh | sh
}

_step_06_agy() {
    if command -v agy &>/dev/null || [[ -x "$HOME/.local/bin/agy" ]]; then
        return 0
    fi
    curl -fsSL https://antigravity.google/cli/install.sh | bash
}

_step_06_jless() {
    export PATH="$HOME/.cargo/bin:$PATH"
    if command -v jless &>/dev/null; then
        return 0
    fi
    cargo install jless
}

_step_06_lazydocker_fallback() {
    if command -v lazydocker &>/dev/null || [[ -x "$HOME/.local/bin/lazydocker" ]]; then
        return 0
    fi

    local ld_url
    ld_url="$(github_latest_asset_url "jesseduffield/lazydocker" 'Linux_x86_64\.tar\.gz$' || true)"
    if [[ -z "$ld_url" ]]; then
        return 2
    fi

    local tmp_dir
    tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/lazydocker.XXXXXX")"
    curl -fsSL "$ld_url" -o "$tmp_dir/lazydocker.tar.gz"
    tar -xzf "$tmp_dir/lazydocker.tar.gz" -C "$tmp_dir" lazydocker
    mkdir -p "$HOME/.local/bin"
    install -m 755 "$tmp_dir/lazydocker" "$HOME/.local/bin/lazydocker"
    rm -rf "$tmp_dir"
}

_step_06_itch_and_butler() {
    # Expõe automaticamente o `butler` embutido do app do itch no PATH de login (Bash/Zsh)
    sudo tee /etc/profile.d/itch-butler.sh > /dev/null <<'EOF'
# Adiciona o butler gerenciado pelo app oficial do itch.io ao PATH
if [ -r "$HOME/.config/itch/broth/butler/.chosen-version" ]; then
    _itch_butler_ver="$(cat "$HOME/.config/itch/broth/butler/.chosen-version")"
    _itch_butler_dir="$HOME/.config/itch/broth/butler/versions/$_itch_butler_ver"
    if [ -d "$_itch_butler_dir" ]; then
        case ":$PATH:" in
            *":$_itch_butler_dir:"*) ;;
            *) export PATH="$_itch_butler_dir:$PATH" ;;
        esac
    fi
    unset _itch_butler_ver _itch_butler_dir
fi
EOF

    # Instala o app oficial do itch.io de forma silenciosa (pode exigir sessão gráfica)
    if [[ ! -d "$HOME/.itch" && ! -d "$HOME/.config/itch/apps/itch" ]]; then
        local tmp_dir archive
        tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/itch-setup.XXXXXX")"
        archive="$tmp_dir/itch-setup.zip"
        curl -fsSL "https://broth.itch.zone/itch-setup/linux-amd64/LATEST/archive/default" -o "$archive"
        unzip -oq "$archive" -d "$tmp_dir"
        chmod +x "$tmp_dir/itch-setup"
        if ! "$tmp_dir/itch-setup" --silent; then
            rm -rf "$tmp_dir"
            return 2
        fi
        rm -rf "$tmp_dir"
    fi
}

_step_06_davincibox() {
    export DBX_CONTAINER_MANAGER=podman

    # Acesso à GPU AMD dentro do contêiner (vale a partir do próximo login)
    sudo usermod -aG render,video "$USER"

    if podman container exists davincibox 2>/dev/null; then
        return 0
    fi

    # Ambos PC e notebook são 100% AMD -> imagem OpenCL/ROCm oficial do davincibox
    distrobox create --yes --name davincibox \
        --image ghcr.io/zelikos/davincibox-opencl:latest
}

step_06_run() {
    run_task "Instalando Rust (rustup)" _step_06_rust
    run_task "Instalando Starship Prompt (preset Pure + λ)" _step_06_starship
    run_task "Instalando Zed Editor" _step_06_zed
    run_task "Instalando Antigravity CLI (agy)" _step_06_agy
    run_task "Instalando jless (via cargo)" _step_06_jless

    local ld_rc
    run_task_soft "Verificando lazydocker (fallback GitHub caso COPR falte)" _step_06_lazydocker_fallback
    ld_rc=$?
    if [[ "$ld_rc" -eq 2 ]]; then
        warn_task "lazydocker" "Não foi possível obter a release Linux_x86_64 em jesseduffield/lazydocker."
    elif [[ "$ld_rc" -ne 0 ]]; then
        return "$ld_rc"
    fi

    local itch_rc
    run_task_soft "Instalando app itch.io e configurando PATH do Butler" _step_06_itch_and_butler
    itch_rc=$?
    if [[ "$itch_rc" -eq 2 ]]; then
        warn_task "itch.io" "itch-setup falhou (pode precisar de sessão gráfica); PATH do Butler foi configurado e você pode baixar/instalar o itch depois."
    elif [[ "$itch_rc" -ne 0 ]]; then
        return "$itch_rc"
    fi

    add_post_note "Starship: lembre de manter o hook de transient prompt no ~/.zshrc (DotFiles)."
    add_post_note "itch.io / Butler: após abrir o app itch pela primeira vez (para baixar o butler), ele entra automaticamente no PATH no próximo login."

    if is_pc; then
        run_task "Preparando contêiner davincibox (AMD OpenCL)" _step_06_davincibox
        add_post_note "DaVinci Resolve: baixe o .run na Blackmagic, rode '<instalador>.run --appimage-extract' e depois: distrobox enter davincibox -- setup-davinci squashfs-root/AppRun distrobox"
    else
        skip_task "Contêiner davincibox (DaVinci Resolve)" "somente perfil PC"
    fi
}
