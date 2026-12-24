#!/usr/bin/env bash
# ==============================================================================
# Etapa 03 — Pacotes do Sistema (DNF) e RPMs Externos
# ==============================================================================

STEP_03_TITLE="Pacotes do Sistema (DNF) e RPMs Externos"

PACKAGES_BASE=(
    # Conectividade e Rede
    NetworkManager-wifi
    wget2-wget
    curl
    bind-utils
    tailscale
    syncthing
    wol
    mosh
    openssh-server
    openssh-clients
    firewalld
    bluez

    # Hardware e Armazenamento
    pciutils
    usbutils
    dosfstools
    lsof
    timeshift
    i2c-tools
    fuse
    fuse-libs
    fuse3

    # Utilitários de Arquivos e Sistema
    unzip
    zip
    tar
    zstd
    git
    jq
    duf
    gh
    file
)

# Dependências e recursos opcionais verificados pelo `dms doctor` (Fedora 45+)
PACKAGES_DMS_DEPS=(
    accountsservice
    power-profiles-daemon
    cups-pk-helper
    oo7-daemon
    oo7-portal
    qt6-qtimageformats
    kf6-kimageformats
    adw-gtk3-theme
    cava
    khal
    fprintd
    xdg-desktop-portal
)

PACKAGES_DEV=(
    # C / C++ e headers de sistema (inclui libxcb/libX11 para crates Rust como jless)
    gcc
    gcc-c++
    clang
    clang-tools-extra
    gdb
    cmake
    make
    ninja-build
    pkgconf-pkg-config
    libxcb-devel
    libX11-devel

    # Python
    python3-devel
    python3-pip
    pipx

    # Java (OpenJDK)
    java-latest-openjdk-devel

    # Lua
    lua
    luarocks

    # Web (Node.js & pnpm)
    nodejs
    nodejs-npm
    pnpm

    # Banco de Dados (PostgreSQL)
    postgresql-server
    postgresql-contrib

    # Docker
    docker-ce
    docker-ce-cli
    containerd.io
    docker-buildx-plugin
    docker-compose-plugin

    # Contêineres rootless (Podman + Distrobox)
    podman
    distrobox
    lshw
)

PACKAGES_CLI=(
    zsh
    nano
    zoxide
    fzf
    ripgrep
    eza
    bat
    stow
    fastfetch
    tldr
    fd-find
    helix
    pass
    cmatrix
    cbonsai
    yazi
    # Dependências opcionais de preview recomendadas pela documentação do Yazi
    # (ffmpeg vem da Etapa 02; fd, rg, fzf, zoxide e jq já estão listados)
    7zip
    poppler-utils
    ImageMagick
    resvg
    wl-clipboard
    onefetch
    asciinema
    lazydocker
    lazygit
    just
)

PACKAGES_DESKTOP=(
    # Áudio, Vídeo e Imagem
    vlc
    obs-studio
    loupe
    snapshot
    gnome-font-viewer
    easyeffects

    # Comunicação (Discord oficial via RPM Fusion Nonfree)
    discord

    # Jogos e Emulação
    steam
    retroarch

    # Produtividade / Escritório
    libreoffice-writer
    libreoffice-calc
    libreoffice-impress

    # Utilitários de Desktop
    papirus-icon-theme
    qbittorrent
    kde-connect
    qt6ct
    flatpak
    gnome-boxes
)

_step_03_install_base() {
    sudo dnf install -y "${PACKAGES_BASE[@]}"
}

_step_03_install_dms_deps() {
    sudo dnf install -y "${PACKAGES_DMS_DEPS[@]}"
}

_step_03_install_dev() {
    sudo dnf install -y "${PACKAGES_DEV[@]}"
}

_step_03_install_cli() {
    sudo dnf install -y "${PACKAGES_CLI[@]}"
}

_step_03_install_desktop() {
    # Evita que weak deps de documentação (libreoffice-help-* -> mimehandler(text/html))
    # puxem o DankMaterialShell oficial do Fedora antes da Etapa 08 (que instala o Dux).
    sudo dnf install -y \
        --exclude='libreoffice-help-*' \
        --exclude=DankMaterialShell \
        --exclude=danksearch \
        --exclude=quickshell \
        --exclude=dgop \
        "${PACKAGES_DESKTOP[@]}"
}

_step_03_install_dbeaver() {
    if rpm -q dbeaver-ce &>/dev/null; then
        return 0
    fi
    sudo dnf install -y "https://dbeaver.io/files/dbeaver-ce-latest-stable.x86_64.rpm"
}

_step_03_install_golem() {
    # GOLEM (anteriormente GodotHub) — https://github.com/Rykode/Golem
    local golem_url
    golem_url="$(github_latest_asset_url "Rykode/Golem" '(x86_64|amd64).*\.rpm$' '\.(sig|asc|sha256)$' || true)"

    if [[ -z "$golem_url" ]]; then
        golem_url="$(github_latest_asset_url "Rykode/Golem" '\.rpm$' '(aarch64|arm64|\.(sig|asc|sha256))$' || true)"
    fi

    if [[ -n "$golem_url" ]]; then
        sudo dnf install -y "$golem_url"
        return 0
    fi

    return 2
}

step_03_run() {
    run_task "Instalando pacotes base do sistema" _step_03_install_base
    run_task "Instalando dependências do DMS (dms doctor)" _step_03_install_dms_deps
    run_task "Instalando pacotes de desenvolvimento" _step_03_install_dev
    run_task "Instalando ferramentas CLI" _step_03_install_cli
    run_task "Instalando aplicativos de desktop e Discord RPM" _step_03_install_desktop
    run_task "Instalando DBeaver Community (RPM)" _step_03_install_dbeaver

    local golem_rc
    run_task_soft "Instalando GOLEM / antigo GodotHub (RPM)" _step_03_install_golem
    golem_rc=$?
    if [[ "$golem_rc" -eq 2 ]]; then
        warn_task "GOLEM" "Não foi possível obter o .rpm em Rykode/Golem (verifique a release manualmente)."
    elif [[ "$golem_rc" -ne 0 ]]; then
        return "$golem_rc"
    fi
}
