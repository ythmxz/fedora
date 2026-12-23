#!/usr/bin/env bash
# ==============================================================================
# Etapa 05 — Fontes, Suporte Completo a Unicode/Emoji e Cursores
# ==============================================================================

STEP_05_TITLE="Fontes, Suporte Unicode/Emoji e Cursores"

# Pacotes base para cobertura máxima de caracteres Unicode e Emojis coloridos
PACKAGES_UNICODE_FONTS=(
    google-noto-color-emoji-fonts
    google-noto-fonts-all
    google-noto-sans-cjk-fonts
    google-noto-serif-cjk-fonts
    default-fonts-core-emoji
    langpacks-fonts-pt
    langpacks-fonts-en
)

# ------------------------------------------------------------------------------
# ESPAÇO PARA FONTES EXTRAS DO USUÁRIO
# Coloque aqui (ou em comentário) as fontes adicionais que você quiser instalar.
# ------------------------------------------------------------------------------

# Fontes disponíveis via DNF (ex.: google-droid-sans-fonts, fira-code-fonts, inter-fonts)
DNF_EXTRA_FONTS=(
    # Adicione pacotes de fontes DNF aqui
)

# Nerd Fonts baixadas direto das releases oficiais (https://github.com/ryanoasis/nerd-fonts)
# Use o nome exato do arquivo .tar.xz da release (ex.: "JetBrainsMono", "FiraCode", "Iosevka")
NERD_FONTS=(
    "AdwaitaMono"
    "ComicShannsMono"
    "CommitMono"
    "DepartureMono"
    "IosevkaMono"
    "JetBrainsMono"
    "Symbols"
    "ZedMono"
    # queria também aquela fonte do minecraft, mas a versão mono feita pra codar
    # Adicione outras Nerd Fonts aqui
)

_step_05_install_unicode_fonts() {
    sudo dnf install -y "${PACKAGES_UNICODE_FONTS[@]}"
}

_step_05_install_extra_dnf_fonts() {
    sudo dnf install -y "${DNF_EXTRA_FONTS[@]}"
}

_step_05_install_nerd_fonts() {
    local font
    for font in "${NERD_FONTS[@]}"; do
        local target_dir="/usr/share/fonts/NerdFonts/${font}"
        sudo mkdir -p "$target_dir"
        curl -fSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${font}.tar.xz" \
            | sudo tar -xJf - -C "$target_dir"
    done
}

_step_05_refresh_font_cache() {
    fc-cache -f
}

_step_05_install_notwaita_cursors() {
    local url
    url="$(github_latest_asset_url "ful1e5/notwaita-cursor" '^Notwaita\.tar\.xz$' || true)"

    if [[ -z "$url" ]]; then
        return 2
    fi

    sudo mkdir -p /usr/share/icons
    curl -fsSL "$url" | sudo tar -xJf - -C /usr/share/icons
}

step_05_run() {
    run_task "Instalando cobertura Unicode completa (Noto All, CJK e Color Emoji)" _step_05_install_unicode_fonts

    if [[ "${#DNF_EXTRA_FONTS[@]}" -gt 0 ]]; then
        run_task "Instalando fontes extras via DNF" _step_05_install_extra_dnf_fonts
    else
        skip_task "Fontes extras via DNF" "nenhuma listada ainda"
    fi

    if [[ "${#NERD_FONTS[@]}" -gt 0 ]]; then
        run_task "Baixando e instalando Nerd Fonts (${NERD_FONTS[*]})" _step_05_install_nerd_fonts
    else
        skip_task "Nerd Fonts" "nenhuma listada"
    fi

    run_task "Atualizando cache de fontes (fc-cache)" _step_05_refresh_font_cache

    local cursor_rc=0
    run_task_soft "Instalando tema de cursores Notwaita" _step_05_install_notwaita_cursors || cursor_rc=$?
    if [[ "$cursor_rc" -eq 2 ]]; then
        warn_task "Notwaita Cursors" "Não foi possível obter o pacote Notwaita.tar.xz na API do GitHub."
    elif [[ "$cursor_rc" -ne 0 ]]; then
        return "$cursor_rc"
    fi
}
