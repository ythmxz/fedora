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
# FONTES EXTRAS VIA DNF (comente ou remova as que não quiser manter)
# Todos os nomes abaixo são pacotes oficiais verificados nos repos do Fedora.
# ------------------------------------------------------------------------------
DNF_EXTRA_FONTS=(
    # --- Sans-serif / UI / Display ---
    rsms-inter-fonts                    # Inter (UI moderna, super legível)
    google-roboto-fonts                 # Roboto (clássica Android/Material)
    open-sans-fonts                     # Open Sans (humanista limpa)
    lato-fonts                          # Lato (amigável e equilibrada)
    julietaula-montserrat-fonts         # Montserrat (geométrica, ótima p/ títulos)
    mozilla-fira-sans-fonts             # Fira Sans (Mozilla)
    ibm-plex-fonts-all                  # IBM Plex (Sans + Serif + Mono)
    redhat-display-fonts                # Red Hat Display (títulos)
    redhat-text-fonts                   # Red Hat Text (corpo de texto)
    weiweihuanghuang-work-sans-fonts    # Work Sans (UI/web moderna)
    vernnobile-nunito-fonts             # Nunito (arredondada)
    impallari-raleway-fonts             # Raleway (elegante p/ display)
    google-rubik-fonts                  # Rubik (geométrica levemente arredondada)

    # --- Serif & Compatibilidade de Documentos (LibreOffice/Web) ---
    sorkintype-merriweather-fonts       # Merriweather (serif p/ leitura em tela)
    liberation-fonts-all                # Equivalente métrico a Arial/Times/Courier
    google-carlito-fonts                # Equivalente métrico a Calibri
    google-crosextra-caladea-fonts      # Equivalente métrico a Cambria

    # --- Mono via DNF (sem patch Nerd Font) ---
    atkinson-hyperlegible-mono-fonts    # Atkinson Hyperlegible Mono (alta legibilidade)
    redhat-mono-fonts                   # Red Hat Mono
    adobe-source-code-pro-fonts         # Source Code Pro (Adobe)
    google-roboto-mono-fonts            # Roboto Mono
    levien-inconsolata-fonts            # Inconsolata
)

# ------------------------------------------------------------------------------
# NERD FONTS (releases oficiais: https://github.com/ryanoasis/nerd-fonts)
# Use o nome exato do arquivo .tar.xz na release. Comente as que não quiser.
# ------------------------------------------------------------------------------
NERD_FONTS=(
    # --- Suas escolhas principais ---
    "AdwaitaMono"                       # Adwaita Mono (GNOME)
    "CommitMono"                        # Commit Mono (neutra e moderna)
    "DepartureMono"                     # Departure Mono (pixelada retrô)
    "Iosevka"                           # Iosevka
    "IosevkaTerm"                       # Iosevka Term (versão otimizada para terminal)
    "JetBrainsMono"                     # JetBrains Mono
    "NerdFontsSymbolsOnly"              # Apenas símbolos/ícones NF (fallback global)
    "ZedMono"                           # Zed Mono

    # --- Populares extras para testar e escolher ---
    "FiraCode"                          # Fira Code (ligaduras clássicas)
    "CascadiaCode"                      # Cascadia Code (Microsoft)
    "GeistMono"                         # Geist Mono (Vercel)
    "Hack"                              # Hack (alta legibilidade em terminal)
    "VictorMono"                        # Victor Mono (itálico cursivo)
    "0xProto"                           # 0xProto (programação limpa)
    "Meslo"                             # Meslo LG (popular em terminais)
    "UbuntuMono"                        # Ubuntu Mono
    "SpaceMono"                         # Space Mono (geométrica/editorial)
)

# Build customizado da Maple Mono NF (--cn --feat cv01,cv32..cv37) via Docker
# Troque para 0 caso queira pular o build (leva alguns minutos na 1ª vez).
ENABLE_MAPLE_MONO_CUSTOM=1
MAPLE_MONO_BUILD_ARGS="--cn --feat cv01,cv32,cv33,cv34,cv35,cv36,cv37"

_step_05_install_unicode_fonts() {
    sudo dnf install -y "${PACKAGES_UNICODE_FONTS[@]}"
}

_step_05_install_emoji_cbdt() {
    # No Fedora 45, `google-noto-color-emoji-fonts` envia apenas Noto-COLRv1.ttf,
    # que falha em vários apps/terminais (Ghostty, Pango, etc.). Instalamos a versão
    # CBDT bitmap oficial do Google e rejeitamos o COLRv1 via fontconfig.
    local target_dir="/usr/share/fonts/NotoColorEmoji"
    local target_font="$target_dir/NotoColorEmoji.ttf"
    if [[ ! -s "$target_font" ]]; then
        sudo mkdir -p "$target_dir"
        curl -fsSL "https://github.com/googlefonts/noto-emoji/raw/main/fonts/NotoColorEmoji.ttf" \
            -o "/tmp/NotoColorEmoji.ttf.part"
        sudo install -m 644 "/tmp/NotoColorEmoji.ttf.part" "$target_font"
        rm -f "/tmp/NotoColorEmoji.ttf.part"
    fi

    sudo mkdir -p /etc/fonts/conf.d
    sudo tee /etc/fonts/conf.d/99-prefer-cbdt-emoji.conf > /dev/null <<'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <selectfont>
    <rejectfont>
      <glob>/usr/share/fonts/google-noto-color-emoji-fonts/Noto-COLRv1.ttf</glob>
    </rejectfont>
  </selectfont>
</fontconfig>
EOF
}

_step_05_install_extra_dnf_fonts() {
    sudo dnf install -y "${DNF_EXTRA_FONTS[@]}"
}

_step_05_install_nerd_fonts() {
    local font
    for font in "${NERD_FONTS[@]}"; do
        local target_dir="/usr/share/fonts/NerdFonts/${font}"
        if [[ -d "$target_dir" && -n "$(ls -A "$target_dir" 2>/dev/null)" ]]; then
            continue
        fi
        sudo mkdir -p "$target_dir"
        curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${font}.tar.xz" \
            | sudo tar -xJf - -C "$target_dir"
    done
}

_step_05_install_monocraft() {
    # Fonte mono inspirada no Minecraft (IdreesInc/Monocraft) — prioriza versão Nerd Fonts
    local target_dir="/usr/share/fonts/Monocraft"
    if [[ -d "$target_dir" && -n "$(ls -A "$target_dir" 2>/dev/null)" ]]; then
        return 0
    fi

    local url
    url="$(github_latest_asset_url "IdreesInc/Monocraft" 'Monocraft-nerd-fonts-patched\.(ttc|otf|ttf)$' || true)"
    if [[ -z "$url" ]]; then
        url="$(github_latest_asset_url "IdreesInc/Monocraft" '^Monocraft\.(ttc|otf|ttf)$' || true)"
    fi
    if [[ -z "$url" ]]; then
        return 2
    fi

    local filename
    filename="$(basename "$url")"
    sudo mkdir -p "$target_dir"
    curl -fsSL "$url" | sudo tee "$target_dir/$filename" > /dev/null
}

_step_05_install_comic_mono() {
    # Comic Mono (dtinth/comic-mono-font) — substitui ComicShannsMono
    local target_dir="/usr/share/fonts/ComicMono"
    if [[ -d "$target_dir" && -n "$(ls -A "$target_dir" 2>/dev/null)" ]]; then
        return 0
    fi

    sudo mkdir -p "$target_dir"
    curl -fsSL "https://dtinth.github.io/comic-mono-font/ComicMono.ttf" \
        | sudo tee "$target_dir/ComicMono.ttf" > /dev/null
    curl -fsSL "https://dtinth.github.io/comic-mono-font/ComicMono-Bold.ttf" \
        | sudo tee "$target_dir/ComicMono-Bold.ttf" > /dev/null
}

_step_05_build_maple_mono_custom() {
    local target_dir="/usr/share/fonts/MapleMonoNF-Custom"
    if [[ -d "$target_dir" && -n "$(find "$target_dir" -type f \( -name '*.ttf' -o -name '*.otf' \) 2>/dev/null | head -n 1)" ]]; then
        return 0
    fi

    local cfg_file="${SCRIPT_DIR}/configs/maple-mono-config.json"
    if [[ ! -f "$cfg_file" ]]; then
        echo "Arquivo de configuração não encontrado: $cfg_file" >&2
        return 2
    fi

    if ! command -v docker &>/dev/null; then
        echo "Docker não encontrado para o build customizado da Maple Mono." >&2
        return 2
    fi

    local tmp_dir
    tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/maple-font.XXXXXX")"
    trap 'rm -rf "$tmp_dir"' EXIT RETURN

    if ! sudo systemctl is-active --quiet docker; then
        sudo systemctl start docker
    fi

    git clone --depth 1 -b variable "https://github.com/subframe7536/maple-font.git" "$tmp_dir/maple-font"
    cp "$cfg_file" "$tmp_dir/maple-font/config.json"
    mkdir -p "$tmp_dir/maple-font/fonts"

    # Usa sudo docker porque a entrada no grupo docker (Etapa 04) só vale após relogin.
    # Passa `python build.py $MAPLE_MONO_BUILD_ARGS` explicitamente pois o Dockerfile
    # oficial da branch variable usa `CMD ["python", "build.py"]` sem ler BUILD_ARGS.
    sudo docker build -t maple-font-custom "$tmp_dir/maple-font"
    # shellcheck disable=SC2086
    sudo docker run --rm \
        -v "$tmp_dir/maple-font/config.json:/app/config.json:ro,Z" \
        -v "$tmp_dir/maple-font/fonts:/app/fonts:Z" \
        maple-font-custom \
        python build.py ${MAPLE_MONO_BUILD_ARGS}

    # Copia variantes NF e NF-CN (se existirem) para disponibilizar "Maple Mono NF" e "Maple Mono NF CN"
    local search_dirs=()
    local sub
    for sub in NF NF-CN; do
        [[ -d "$tmp_dir/maple-font/fonts/$sub" ]] && search_dirs+=("$tmp_dir/maple-font/fonts/$sub")
    done
    if [[ "${#search_dirs[@]}" -eq 0 ]]; then
        search_dirs=("$tmp_dir/maple-font/fonts")
    fi

    local built_count
    built_count="$(find "${search_dirs[@]}" -type f \( -name '*.ttf' -o -name '*.otf' \) | wc -l)"
    if [[ "$built_count" -eq 0 ]]; then
        echo "Nenhum arquivo .ttf/.otf encontrado após o build da Maple Mono." >&2
        sudo docker image rm -f maple-font-custom >/dev/null 2>&1 || true
        return 2
    fi

    sudo mkdir -p "$target_dir"
    find "${search_dirs[@]}" -type f \( -name '*.ttf' -o -name '*.otf' \) -exec sudo cp {} "$target_dir/" \;
    sudo docker image rm -f maple-font-custom >/dev/null 2>&1 || true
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

    local emoji_rc
    run_task_soft "Instalando Noto Color Emoji (CBDT) e regra fontconfig" _step_05_install_emoji_cbdt
    emoji_rc=$?
    if [[ "$emoji_rc" -ne 0 ]]; then
        warn_task "Emoji CBDT" "Não foi possível baixar NotoColorEmoji.ttf (mantendo pacote padrão do sistema)."
    fi

    if [[ "${#DNF_EXTRA_FONTS[@]}" -gt 0 ]]; then
        run_task "Instalando fontes populares via DNF (${#DNF_EXTRA_FONTS[@]} pacotes)" _step_05_install_extra_dnf_fonts
    else
        skip_task "Fontes extras via DNF" "nenhuma listada"
    fi

    if [[ "${#NERD_FONTS[@]}" -gt 0 ]]; then
        run_task "Baixando e instalando Nerd Fonts (${#NERD_FONTS[@]} famílias)" _step_05_install_nerd_fonts
    else
        skip_task "Nerd Fonts" "nenhuma listada"
    fi

    local mc_rc
    run_task_soft "Instalando Monocraft (Nerd Fonts patched)" _step_05_install_monocraft
    mc_rc=$?
    if [[ "$mc_rc" -eq 2 ]]; then
        warn_task "Monocraft" "Não foi possível obter a release em IdreesInc/Monocraft."
    elif [[ "$mc_rc" -ne 0 ]]; then
        return "$mc_rc"
    fi

    run_task "Instalando Comic Mono (dtinth/comic-mono-font)" _step_05_install_comic_mono

    if [[ "$ENABLE_MAPLE_MONO_CUSTOM" -eq 1 ]]; then
        local maple_rc
        run_task_soft "Compilando e instalando Maple Mono NF Custom (Docker + --cn)" _step_05_build_maple_mono_custom
        maple_rc=$?
        if [[ "$maple_rc" -eq 2 ]]; then
            warn_task "Maple Mono Custom" "Build customizado não concluído (veja o log; você pode rodar './setup.sh --only 5' depois)."
        elif [[ "$maple_rc" -ne 0 ]]; then
            warn_task "Maple Mono Custom" "Erro durante o build Docker da Maple Mono (continuando setup; veja o log)."
        fi
    else
        skip_task "Maple Mono NF Custom" "desativado (ENABLE_MAPLE_MONO_CUSTOM=0)"
    fi

    run_task "Atualizando cache de fontes (fc-cache)" _step_05_refresh_font_cache

    local cursor_rc
    run_task_soft "Instalando tema de cursores Notwaita" _step_05_install_notwaita_cursors
    cursor_rc=$?
    if [[ "$cursor_rc" -eq 2 ]]; then
        warn_task "Notwaita Cursors" "Não foi possível obter o pacote Notwaita.tar.xz na API do GitHub."
    elif [[ "$cursor_rc" -ne 0 ]]; then
        return "$cursor_rc"
    fi
}
