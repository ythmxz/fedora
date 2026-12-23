#!/usr/bin/env bash
# ==============================================================================
# Etapa 07 — Flatpaks, Spicetify (+ Marketplace) e AppImages
# ==============================================================================

STEP_07_TITLE="Flatpaks, Spicetify e AppImages"

FLATPAK_APPS=(
    com.spotify.Client
    com.getpostman.Postman
    io.github.Foldex.AdwSteamGtk
)

_step_07_flatpaks() {
    export XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:/var/lib/flatpak/exports/share:$HOME/.local/share/flatpak/exports/share"

    sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    sudo flatpak install -y --noninteractive flathub "${FLATPAK_APPS[@]}"
}

_step_07_spicetify_cli() {
    if [[ ! -x "$HOME/.spicetify/spicetify" ]]; then
        # Responde "n" ao prompt de Marketplace para configurarmos os caminhos Flatpak antes
        echo "n" | (curl -fsSL https://raw.githubusercontent.com/spicetify/cli/main/install.sh | sed 's|< /dev/tty||g' | sh)
    fi
}

_step_07_spicetify_configure_flatpak() {
    export PATH="$HOME/.spicetify:$PATH"

    local spotify_dir="/var/lib/flatpak/app/com.spotify.Client/x86_64/stable/active/files/extra/share/spotify"
    local spotify_prefs_dir="$HOME/.var/app/com.spotify.Client/config/spotify"
    local spotify_prefs="$spotify_prefs_dir/prefs"

    # 1. Permissões conforme documentação oficial do Spicetify para Flatpak
    if [[ -d "$spotify_dir" ]]; then
        sudo chmod a+wr "$spotify_dir"
        sudo chmod a+wr -R "$spotify_dir/Apps"
    else
        echo "Diretório do Spotify Flatpak não encontrado: $spotify_dir" >&2
        return 1
    fi

    # 2. Garante o arquivo prefs com caminho absoluto (Spicetify não expande ~)
    mkdir -p "$spotify_prefs_dir"
    touch "$spotify_prefs"

    # 3. Configura caminhos no config-xpui.ini antes de instalar o Marketplace
    spicetify config spotify_path "$spotify_dir"
    spicetify config prefs_path "$spotify_prefs"

    # 4. Backup + apply inicial (pode requerer abrir o Spotify 1x se prefs estiver vazio)
    if ! spicetify backup apply; then
        return 2
    fi
}

_step_07_spicetify_marketplace() {
    export PATH="$HOME/.spicetify:$PATH"

    local mp_dir="${XDG_CONFIG_HOME:-$HOME/.config}/spicetify/CustomApps/marketplace"
    if [[ ! -d "$mp_dir" ]]; then
        curl -fsSL https://raw.githubusercontent.com/spicetify/marketplace/main/resources/install.sh | sh
    fi

    spicetify apply || return 2
}

_step_07_spicetify_listening_stats() {
    # Instalador oficial Linux do Xndr2/listening-stats (com ~/.spicetify no PATH)
    export PATH="$HOME/.spicetify:$PATH"

    if ! curl -fsSL https://raw.githubusercontent.com/Xndr2/listening-stats/main/install.sh | bash; then
        return 2
    fi
}

_step_07_download_appimage_common() {
    local downloads_dir
    downloads_dir="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
    mkdir -p "$downloads_dir"

    # 1º: AppManager (único com chmod +x direto para gerenciar os demais)
    local appmanager_url
    appmanager_url="$(github_latest_asset_url "kem-a/AppManager" 'anylinux-x86_64\.AppImage$' '\.zsync$' || true)"
    if [[ -n "$appmanager_url" ]]; then
        curl -fsSL "$appmanager_url" -o "$downloads_dir/AppManager.AppImage"
        chmod +x "$downloads_dir/AppManager.AppImage"
    else
        echo "Aviso: não foi possível obter URL do AppManager." >&2
    fi

    # 2º: Zen Browser (sem chmod +x, integrado via AppManager)
    curl -fsSL "https://github.com/zen-browser/desktop/releases/latest/download/zen-x86_64.AppImage" \
        -o "$downloads_dir/zen.AppImage"

    # 3º: Obsidian (sem chmod +x, integrado via AppManager)
    local obsidian_url
    obsidian_url="$(github_latest_asset_url "obsidianmd/obsidian-releases" '^Obsidian-.*\.AppImage$' 'arm64' || true)"
    if [[ -n "$obsidian_url" ]]; then
        curl -fsSL "$obsidian_url" -o "$downloads_dir/Obsidian.AppImage"
    else
        echo "Aviso: não foi possível obter URL do Obsidian." >&2
    fi
}

_step_07_download_appimage_pc() {
    local downloads_dir
    downloads_dir="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
    mkdir -p "$downloads_dir"

    # YARC Launcher (YARG)
    local yarg_url
    yarg_url="$(github_latest_asset_url "YARC-Official/YARC-Launcher" 'amd64\.AppImage$' '\.(sig|tar\.gz|zsync)$' || true)"
    if [[ -n "$yarg_url" ]]; then
        curl -fsSL "$yarg_url" -o "$downloads_dir/YARC-Launcher.AppImage"
    else
        echo "Aviso: não foi possível obter URL do YARC Launcher." >&2
    fi

    # Clone Hero Chart Manager
    local chm_url
    chm_url="$(github_latest_asset_url "xlzipx/clone-hero-chart-manager" 'linux-x86_64\.AppImage$' '\.(sig|zsync)$' || true)"
    if [[ -n "$chm_url" ]]; then
        curl -fsSL "$chm_url" -o "$downloads_dir/CHM.AppImage"
    else
        echo "Aviso: não foi possível obter URL do Clone Hero Chart Manager." >&2
    fi
}

step_07_run() {
    run_task "Configurando Flathub e instalando Flatpaks (Spotify, Postman, AdwSteamGtk)" _step_07_flatpaks
    run_task "Instalando Spicetify CLI" _step_07_spicetify_cli

    local sp_rc=0
    run_task_soft "Configurando Spicetify para Spotify Flatpak (permissões e caminhos)" _step_07_spicetify_configure_flatpak || sp_rc=$?
    if [[ "$sp_rc" -eq 2 ]]; then
        warn_task "Spicetify" "Spotify precisa ser aberto 1 vez para popular 'prefs'; depois rode: spicetify backup apply"
    elif [[ "$sp_rc" -ne 0 ]]; then
        return "$sp_rc"
    fi

    local mp_rc=0
    run_task_soft "Instalando Spicetify Marketplace" _step_07_spicetify_marketplace || mp_rc=$?
    if [[ "$mp_rc" -eq 2 ]]; then
        warn_task "Spicetify Marketplace" "Marketplace instalado; finalize com 'spicetify backup apply' após abrir o Spotify 1 vez."
    elif [[ "$mp_rc" -ne 0 ]]; then
        return "$mp_rc"
    fi

    local ls_rc=0
    run_task_soft "Instalando Spicetify CustomApp: listening-stats" _step_07_spicetify_listening_stats || ls_rc=$?
    if [[ "$ls_rc" -eq 2 ]]; then
        warn_task "listening-stats" "Não foi possível finalizar a instalação do listening-stats (se o Spotify ainda não foi aberto 1x, abra e rode o instalador/spicetify apply)."
    elif [[ "$ls_rc" -ne 0 ]]; then
        return "$ls_rc"
    fi

    run_task "Baixando AppImages comuns (AppManager, Zen Browser, Obsidian)" _step_07_download_appimage_common
    add_post_note "AppImages: abra o AppManager em ~/Downloads para integrar os AppImages em ~/Applications."

    if is_pc; then
        run_task "Baixando AppImages exclusivos do PC (YARG e Clone Hero Chart Manager)" _step_07_download_appimage_pc
    else
        skip_task "AppImages exclusivos do PC (YARG e CHM)" "somente perfil PC"
    fi
}
