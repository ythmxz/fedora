#!/usr/bin/env bash

# ==============================================================================
# Script de Configuração Pós-Instalação - Fedora Everything
# ==============================================================================

set -eo pipefail

# 1. Checagens Iniciais e Credenciais
# ------------------------------------------------------------------------------
if [ "$EUID" -eq 0 ]; then
    echo "Erro: Não execute este script como root ou sudo!"
    echo "Execute como usuário normal: ./setup.sh"
    exit 1
fi

echo "==> Solicitando credenciais sudo..."
sudo -v

# Mantém o sudo ativo em background enquanto o script rodar
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &
SUDO_KEEP_ALIVE_PID=$!
trap 'kill "$SUDO_KEEP_ALIVE_PID" 2>/dev/null || true' EXIT

# 2. Criação dos Diretórios do Usuário (incluindo Projects)
# ------------------------------------------------------------------------------
echo "==> Configurando diretórios padrão do usuário..."
sudo dnf install -y xdg-user-dirs
xdg-user-dirs-update
mkdir -p "$HOME/Projects"

# também adicionar os diretórios "DotFiles" e "Godot"

# 3. Otimização do DNF
# ------------------------------------------------------------------------------
echo "==> Configurando otimizações do DNF..."
sudo mkdir -p /etc/dnf
sudo tee /etc/dnf/dnf.conf > /dev/null << 'EOF'
[main]
defaultyes=True
fastestmirror=True
max_parallel_downloads=10
skip_unavailable=True
EOF

# adicionar configuração do GRUB pra arrumar resolução e etc

echo "==> Atualizando repositórios e sistema..."
sudo dnf update -y --refresh

# 4. Repositórios Extras e Codecs Multimídia
# ------------------------------------------------------------------------------
echo "==> Habilitando RPM Fusion e repositórios de codecs..."
sudo dnf install -y \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm" \
    "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm"

sudo dnf config-manager setopt fedora-cisco-openh264.enabled=1
sudo dnf install -y rpmfusion-\*-appstream-data

echo "==> Configurando codecs e aceleração de vídeo..."
sudo dnf swap -y ffmpeg-free ffmpeg --allowerasing
sudo dnf install -y @multimedia --setopt="install_weak_deps=False" --exclude=PackageKit-gstreamer-plugin

sudo dnf install -y mesa-va-drivers-freeworld
sudo dnf swap -y mesa-vulkan-drivers{,-freeworld}

sudo dnf install -y mesa-va-drivers-freeworld.i686
sudo dnf swap -y mesa-vulkan-drivers{,-freeworld}.i686

# 5. Habilitação de Repositórios de Terceiros e COPRs
# ------------------------------------------------------------------------------
echo "==> Configurando repositórios de terceiros (Docker, COPR)..."

# Repositório Oficial do Docker
sudo dnf config-manager addrepo --overwrite --from-repofile https://download.docker.com/linux/fedora/docker-ce.repo

# COPRs
sudo dnf copr enable -y lihaohong/yazi
sudo dnf copr enable -y atim/lazygit
sudo dnf copr enable -y atim/lazydocker

# adicionar o repo Terra e o do ArtCraft:
# sudo dnf config-manager addrepo --from-repofile=https://getartcraft.com/rpm/artcraft.repo

# 6. Listas de Pacotes do Sistema (DNF)
# ------------------------------------------------------------------------------
echo "==> Definindo pacotes para instalação..."

PACKAGES_BASE=(
    # Conectividade e Rede
    NetworkManager-wifi
    wget
    bind-utils
    tailscale
    syncthing
    wol
    mosh

    # Hardware e Armazenamento
    pciutils
    usbutils
    dosfstools
    lsof
    timeshift
    i2c-tools

    # Utilitários de Arquivos e Sistema
    unzip
    zip
    tar
    zstd
    git
    jq
    duf
    gh
    pk-cups-helper
)

PACKAGES_DEV=(
    # C / C++
    gcc
    gcc-c++
    clang
    clang-tools-extra
    gdb
    cmake
    make
    ninja-build
    pkgconf-pkg-config

    # Python
    python3-devel
    python3-pip
    pipx

    # Java (OpenJDK)
    java-latest-openjdk-devel

    # Lua
    lua
    luarocks

    # Web Development (Node.js & pnpm)
    nodejs
    npm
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

    # Contêineres rootless (davincibox: DaVinci Resolve via Distrobox + Podman)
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
    cava
    yazi
    onefetch
    asciinema
    lazydocker
    lazygit
    just
    khal
)

PACKAGES_DESKTOP=(
    # Áudio, Vídeo e Imagem
    vlc
    obs-studio
    loupe
    snapshot
    gnome-font-viewer
    easyeffects
    kf6-kimageformats
    # adicionar gravador de som do gnome

    # Jogos e Emulação
    steam
    retroarch

    # Utilitários de Desktop
    papirus-icon-theme
    qbittorrent
    kdeconnectd
    adw-gtk3-theme
    qt6ct
    flatpak
    gnome-boxes

    # Fontes
    jetbrains-mono-fonts-all # falei sobre as fontes mais abaixo nas NF
)

echo "==> Instalando pacotes DNF agrupados..."
sudo dnf install -y \
    "${PACKAGES_BASE[@]}" \
    "${PACKAGES_DEV[@]}" \
    "${PACKAGES_CLI[@]}" \
    "${PACKAGES_DESKTOP[@]}"

# 7. RPMs Externos Diretos
# ------------------------------------------------------------------------------
echo "==> Instalando pacotes RPM externos..."

# Vesktop
sudo dnf install -y https://vencord.dev/download/vesktop/amd64/rpm # mudar para o discord oficial

# DBeaver Community
sudo dnf install -y https://dbeaver.io/files/dbeaver-ce-latest-stable.x86_64.rpm

# GodotHub (agora chama GOLEM, procurar se o repo ainda se chama igual) (busca da release mais recente do GitHub)
echo "Baixando e instalando GodotHub..."
GODOTHUB_RPM_URL=$(curl -s https://api.github.com/repos/RykoTheDev/GodotHub/releases/latest \
    | grep "browser_download_url.*linux-x86_64\.rpm" \
    | grep -v "\.sig" \
    | head -n 1 \
    | cut -d '"' -f 4 || true)

if [ -n "$GODOTHUB_RPM_URL" ]; then
    sudo dnf install -y "$GODOTHUB_RPM_URL"
else
    echo "Aviso: Não foi possível obter o RPM do GodotHub automaticamente."
fi

# 8. Pós-Instalação: Serviços, Shell e Cache do Sistema
# ------------------------------------------------------------------------------
echo "==> Executando configurações pós-instalação de serviços e sistema..."

# Docker: habilita o serviço e adiciona usuário ao grupo
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"

# PostgreSQL: inicializa o cluster de banco de dados e habilita o serviço
if ! sudo test -f /var/lib/pgsql/data/PG_VERSION; then
    echo "Inicializando cluster do PostgreSQL..."
    sudo postgresql-setup --initdb
fi
sudo systemctl enable --now postgresql

# Tailscale: habilita o daemon
sudo systemctl enable tailscaled.service

# i2c: carrega o módulo i2c-dev no boot e configura grupo/regras udev sem root
echo "Configurando i2c (módulo de kernel e grupo)..."
sudo groupadd -f i2c
sudo usermod -aG i2c "$USER"
echo "i2c-dev" | sudo tee /etc/modules-load.d/i2c-dev.conf > /dev/null
sudo modprobe i2c-dev 2>/dev/null || true
sudo tee /etc/udev/rules.d/99-i2c.rules > /dev/null << 'EOF'
KERNEL=="i2c-[0-9]*", GROUP="i2c", MODE="0660"
EOF

# SSH: cliente (~/.ssh/config), servidor (sshd + hardening) e firewall
echo "==> Configurando SSH..."

# Diretório do usuário com permissões corretas e config do cliente (não sobrescreve se já existir)
mkdir -p "$HOME/.ssh/sockets"
chmod 700 "$HOME/.ssh"
if [ ! -f "$HOME/.ssh/config" ]; then
    cat > "$HOME/.ssh/config" << 'EOF'
Host *
    ServerAliveInterval 60
    ServerAliveCountMax 3
    AddKeysToAgent yes
    StrictHostKeyChecking accept-new
    ControlMaster auto
    ControlPath ~/.ssh/sockets/%r@%h-%p
    ControlPersist 10m
EOF
fi
chmod 600 "$HOME/.ssh/config"

# Servidor: drop-in com prefixo 10- para vencer os padrões do Fedora (50-redhat.conf).
# Login por senha só é desativado se já existir ao menos uma chave em authorized_keys,
# evitando ficar trancado para fora. Reexecutar o script após adicionar chaves aplica o bloqueio.
SSHD_DROPIN="/etc/ssh/sshd_config.d/10-setup-hardening.conf"
{
    echo "# Gerado pelo setup.sh"
    echo "PermitRootLogin no"
    echo "MaxAuthTries 3"
    echo "LoginGraceTime 30"
    echo "X11Forwarding no"
    echo "ClientAliveInterval 60"
    echo "ClientAliveCountMax 3"
    if [ -s "$HOME/.ssh/authorized_keys" ]; then
        echo "PasswordAuthentication no"
        echo "KbdInteractiveAuthentication no"
    fi
} | sudo tee "$SSHD_DROPIN" > /dev/null

if sudo sshd -t; then
    sudo systemctl enable sshd
    sudo systemctl reload-or-restart sshd
else
    echo "Aviso: configuração do sshd inválida, removendo $SSHD_DROPIN"
    sudo rm -f "$SSHD_DROPIN"
fi

# Firewall: libera SSH (TCP 22) e Mosh (UDP 60000-61000) se o firewalld estiver ativo
if systemctl is-active --quiet firewalld; then
    sudo firewall-cmd --permanent --add-service=ssh --add-service=mosh
    sudo firewall-cmd --reload
fi

# adicionar config de firewall do kdeconnect

# Configuração do Git
echo "==> Configurando Git..."
git config --global init.defaultBranch main

# Criação e inicialização de configurações de CLI (Fastfetch, Helix, Yazi)
echo "==> Inicializando diretórios e arquivos de configuração em ~/.config..."

# Fastfetch: gera config.jsonc oficial caso não exista
if command -v fastfetch &>/dev/null && [ ! -f "$HOME/.config/fastfetch/config.jsonc" ]; then
    echo "Gerando configuração padrão do Fastfetch..."
    true | fastfetch --gen-config
fi

# Helix
mkdir -p "$HOME/.config/helix"
if [ ! -f "$HOME/.config/helix/config.toml" ]; then
    touch "$HOME/.config/helix/config.toml"
fi

# Yazi
mkdir -p "$HOME/.config/yazi"
if [ ! -f "$HOME/.config/yazi/yazi.toml" ]; then
    touch "$HOME/.config/yazi/yazi.toml"
fi

# Starship
if [ ! -f "$HOME/.config/starship.toml" ]; then
    touch "$HOME/.config/starship.toml"
fi

# Instalação do Tema de Cursores Notwaita (extraído para /usr/share/icons)
echo "==> Baixando e instalando pacote de cursores Notwaita..."
NOTWAITA_URL=$(curl -s https://api.github.com/repos/ful1e5/notwaita-cursor/releases/latest \
    | grep "browser_download_url.*Notwaita\.tar\.xz" \
    | cut -d '"' -f 4 || true)

if [ -n "$NOTWAITA_URL" ]; then
    sudo mkdir -p /usr/share/icons
    curl -fL "$NOTWAITA_URL" | sudo tar -xJf - -C /usr/share/icons
else
    echo "Aviso: Não foi possível baixar o pacote de cursores Notwaita."
fi

# Instalação JetBrains Mono Nerd Font
echo "==> Baixando e instalando JetBrains Mono Nerd Font..."
sudo mkdir -p /usr/share/fonts/JetBrainsMonoNerd
curl -fSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz" \
    | sudo tar -xJf - -C /usr/share/fonts/JetBrainsMonoNerd || true

# Atualiza cache de fontes para JetBrains Mono e Nerd Font ficarem prontas
fc-cache -f

# essa parte de fonte tem que organizar melhor, também tem outras fontes que eu quero adicionar, além de arrumar a parte de emojis

# 9. Instaladores de Linguagens e Ferramentas (User-level)
# ------------------------------------------------------------------------------
echo "==> Instalando Rust (via rustup modo não-interativo)..."
if ! command -v rustup &>/dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
fi

echo "==> Instalando Starship Prompt..."
curl -sS https://starship.rs/install.sh | sh -s -- --yes

# Pra configuração do Starship eu quero a preset Pure, garantindo que o transient prompt esteja funcionando e trocando a seta pelo símbolo lambda (λ)

echo "==> Instalando Zed Editor..."
curl -f https://zed.dev/install.sh | sh

echo "==> Instalando Butler (CLI do itch.io)..."
if ! command -v butler &>/dev/null; then
    mkdir -p "$HOME/.local/bin"
    curl -fL -o /tmp/butler.zip "https://broth.itch.zone/butler/linux-amd64/LATEST/archive/default"
    unzip -q -o /tmp/butler.zip -d "$HOME/.local/bin"
    rm -f /tmp/butler.zip
    chmod +x "$HOME/.local/bin/butler"
fi # trocar pela instalação do app do itch, e colocando o butler que vem embutido no path, algo tipo:
# export PATH="/home/yuri/.config/itch/broth/butler/versions/$(cat "/home/yuri/.config/itch/broth/butler/.chosen-version"):$PATH"

# 10. Flatpaks
# ------------------------------------------------------------------------------
echo "==> Configurando Flatpak e Flathub..."
# Atualiza XDG_DATA_DIRS na sessão corrente para evitar avisos de diretório do Flatpak
export XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:/var/lib/flatpak/exports/share:$HOME/.local/share/flatpak/exports/share"

sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

echo "==> Instalando aplicativos Flatpak..."
sudo flatpak install -y --noninteractive flathub com.spotify.Client
sudo flatpak install -y --noninteractive flathub com.getpostman.Postman
sudo flatpak install -y --noninteractive flathub io.github.Foldex.AdwSteamGtk

# 11. Spicetify CLI, Marketplace e Integração com Spotify Flatpak (Consultar a documentação do spicetify para ver se tá tudo correto)
# ------------------------------------------------------------------------------
echo "==> Instalando Spicetify CLI..."
if [ ! -x "$HOME/.spicetify/spicetify" ]; then
    echo "n" | (curl -fsSL https://raw.githubusercontent.com/spicetify/cli/main/install.sh | sed 's|< /dev/tty||g' | sh)
fi

# Garante spicetify no PATH da sessão atual para o instalador do Marketplace
export PATH="$HOME/.spicetify:$PATH"

echo "==> Instalando Spicetify Marketplace..."
if [ ! -d "$HOME/.spicetify/CustomApps/marketplace" ]; then
    curl -fsSL https://raw.githubusercontent.com/spicetify/marketplace/main/resources/install.sh | sh || true
fi

# Configuração pós-instalação do Spicetify para o Spotify Flatpak
echo "==> Configurando Spicetify para o Spotify Flatpak..."
SPOTIFY_FLATPAK_DIR="/var/lib/flatpak/app/com.spotify.Client/x86_64/stable/active/files/extra/share/spotify"
SPOTIFY_PREFS_DIR="$HOME/.var/app/com.spotify.Client/config/spotify"

if [ -d "$SPOTIFY_FLATPAK_DIR" ]; then
    sudo chmod a+wr "$SPOTIFY_FLATPAK_DIR"
    sudo chmod a+wr -R "$SPOTIFY_FLATPAK_DIR/Apps"
fi

mkdir -p "$SPOTIFY_PREFS_DIR"
touch "$SPOTIFY_PREFS_DIR/prefs"

sudo flatpak override --filesystem="$HOME/.spicetify" com.spotify.Client
sudo flatpak override --filesystem="$HOME/.config/spicetify" com.spotify.Client

if command -v spicetify >/dev/null 2>&1; then
    spicetify config spotify_path "$SPOTIFY_FLATPAK_DIR"
    spicetify config prefs_path "$SPOTIFY_PREFS_DIR/prefs"
    spicetify backup apply || true
fi

# 12. AppImages (Download em ~/Downloads para Integração via AppManager)
# ------------------------------------------------------------------------------
DOWNLOADS_DIR="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
mkdir -p "$DOWNLOADS_DIR"
echo "==> Baixando AppImages para $DOWNLOADS_DIR..."

# 1º: AppManager (único que recebe permissão de execução diretamente pelo script)
echo "Baixando AppManager..."
APPMANAGER_URL=$(curl -s https://api.github.com/repos/kem-a/AppManager/releases/latest \
    | grep "browser_download_url.*anylinux-x86_64\.AppImage" \
    | grep -v "\.zsync" \
    | head -n 1 \
    | cut -d '"' -f 4 || true)
if [ -n "$APPMANAGER_URL" ]; then
    curl -fL "$APPMANAGER_URL" -o "$DOWNLOADS_DIR/AppManager.AppImage"
    chmod +x "$DOWNLOADS_DIR/AppManager.AppImage"
fi

# 2º: Zen Browser (sem chmod +x, instalado/gerenciado via AppManager)
echo "Baixando Zen Browser..."
curl -fL "https://github.com/zen-browser/desktop/releases/latest/download/zen-x86_64.AppImage" \
    -o "$DOWNLOADS_DIR/zen.AppImage"

# 3º: Obsidian (sem chmod +x, instalado/gerenciado via AppManager)
echo "Baixando Obsidian..."
OBSIDIAN_URL=$(curl -s https://api.github.com/repos/obsidianmd/obsidian-releases/releases/latest \
    | grep "browser_download_url.*Obsidian-.*\.AppImage" \
    | grep -v "arm64" \
    | head -n 1 \
    | cut -d '"' -f 4 || true)
if [ -n "$OBSIDIAN_URL" ]; then
    curl -fL "$OBSIDIAN_URL" -o "$DOWNLOADS_DIR/Obsidian.AppImage"
fi

# 4º: YARG via YARC Launcher (sem chmod +x, instalado/gerenciado via AppManager)
# A aspa final no grep exclui os arquivos .sig e .tar.gz do mesmo release
echo "Baixando YARC Launcher (YARG)..."
YARG_URL=$(curl -s https://api.github.com/repos/YARC-Official/YARC-Launcher/releases/latest \
    | grep 'browser_download_url.*amd64\.AppImage"' \
    | head -n 1 \
    | cut -d '"' -f 4 || true)
if [ -n "$YARG_URL" ]; then
    curl -fL "$YARG_URL" -o "$DOWNLOADS_DIR/YARC-Launcher.AppImage"
else
    echo "Aviso: Não foi possível obter o AppImage do YARC Launcher automaticamente."
fi

# 5º: Clone Hero Chart Manager (sem chmod +x, instalado/gerenciado via AppManager)
echo "Baixando Clone Hero Chart Manager..."
CHM_URL=$(curl -s https://api.github.com/repos/xlzipx/clone-hero-chart-manager/releases/latest \
    | grep 'browser_download_url.*linux-x86_64\.AppImage"' \
    | head -n 1 \
    | cut -d '"' -f 4 || true)
if [ -n "$CHM_URL" ]; then
    curl -fL "$CHM_URL" -o "$DOWNLOADS_DIR/CHM.AppImage"
else
    echo "Aviso: Não foi possível obter o AppImage do Clone Hero Chart Manager automaticamente."
fi # Essa parte do YARG e do Clone Hero Chart Manager vai ser só pro PC, tem que por um argumento tipo -pc --pc sla, pra ativar essas partes.

# 13. davincibox (DaVinci Resolve em contêiner Distrobox + Podman) (essa parte também é só de pc)
# ------------------------------------------------------------------------------
# O instalador do DaVinci Resolve exige cadastro na Blackmagic e não pode ser baixado
# automaticamente: o script apenas prepara o contêiner. Veja as instruções ao final.
echo "==> Configurando davincibox..."
export DBX_CONTAINER_MANAGER=podman

# Acesso à GPU dentro do contêiner (vale a partir do próximo login)
sudo usermod -aG render,video "$USER"

if podman container exists davincibox 2>/dev/null; then
    echo "Contêiner davincibox já existe, pulando criação."
elif lspci | grep -iE "vga|3d|display" | grep -i nvidia > /dev/null; then
    echo "GPU NVIDIA detectada: criando davincibox com acesso à GPU via CDI..."
    distrobox create --yes --name davincibox \
        --image ghcr.io/zelikos/davincibox:latest \
        --additional-flags "--device nvidia.com/gpu=all"
    echo "Aviso: com NVIDIA é necessário instalar o nvidia-container-toolkit manualmente."
else
    echo "GPU Intel/AMD (ou sem GPU dedicada): criando davincibox com OpenCL..."
    distrobox create --yes --name davincibox \
        --image ghcr.io/zelikos/davincibox-opencl:latest
fi

# 14. Customizações Finais do Ambiente (Dux)
# ------------------------------------------------------------------------------
echo "==> Instalando Dux..."

# Instala o Dux com o compositor Niri como base
curl -fsSL https://install.duxlabs.dev | sh -s -- -c niri -t ghostty --all-features -y

sudo dnf autoremove -y
sudo dnf clean all

echo "=============================================================================="
echo "Configuração concluída com sucesso!"
echo "Recomenda-se reiniciar o sistema para aplicar todas as mudanças (grupos e shell)."
echo ""
echo "Próximos passos manuais:"
echo "  - AppImages: abra o AppManager em ~/Downloads para instalar e integrar os AppImages em ~/Applications."
echo "  - DaVinci Resolve: baixe o instalador (.run) no site da Blackmagic, rode"
echo "    '<instalador>.run --appimage-extract' e depois:"
echo "    distrobox enter davincibox -- setup-davinci squashfs-root/AppRun distrobox"
echo "  - SSH: adicione suas chaves em ~/.ssh/authorized_keys e rode o script de novo"
echo "    para desativar o login por senha."
echo "=============================================================================="

# uma outra parte é que esse script poderia pegar os arquivos do meu repo de DotFiles e configurar eles com o GNU stow, que já é instalado por aqui
# https://github.com/ythmxz/DotFiles.git

# Outra coisa, eu queria que as etapas (no caso seriam os scripts) tivessem uma visualização melhor no terminal
# Por exemplo, durante a execução daquele script as partes que fossem acabando ficassem com uma checklist, e quando o script acabar e passar pro próximo aparecer o script como concluído, algo tipo, sla:
#
# [...] Parte 1 - Configuração Inicial
# | ✓ - Configuração do DNF (deu bom aqui)
# | ➡ - Configuração do GRUB (em andamento aqui)
# | ✗ - Configuração do sla (aí aqui pararia e colocaria o erro em seguida)

# Aí supondo que a parte 1 acabou bem
#
# [OK] Parte 1 - Configuração Inicial
# [...] Parte 2 - sla
# | ➡ - bla bla bla
#
# algo seguindo por essa linha, enfim, algo que facilite a visualização ao invés de só ir printando tudo e não apagando nada.
#
