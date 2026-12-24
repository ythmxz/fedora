#!/usr/bin/env bash
# ==============================================================================
# Etapa 02 — Repositórios Extras e Codecs Multimídia (100% AMD)
# ==============================================================================

STEP_02_TITLE="Repositórios e Codecs Multimídia (AMD)"

_step_02_rpmfusion() {
    local fedora_ver
    fedora_ver="$(rpm -E %fedora)"

    sudo dnf install -y \
        "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${fedora_ver}.noarch.rpm" \
        "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${fedora_ver}.noarch.rpm"

    sudo dnf config-manager setopt fedora-cisco-openh264.enabled=1
    sudo dnf install -y rpmfusion-free-appstream-data rpmfusion-nonfree-appstream-data
}

_step_02_codecs_amd() {
    # Garante ffmpeg completo do RPM Fusion (funciona tanto se ffmpeg-free existir quanto em install mínima)
    if ! rpm -q ffmpeg &>/dev/null; then
        if rpm -q ffmpeg-free &>/dev/null; then
            sudo dnf swap -y ffmpeg-free ffmpeg --allowerasing
        else
            sudo dnf install -y ffmpeg --allowerasing
        fi
    fi

    # Grupo multimídia oficial conforme documentação do RPM Fusion (sintaxe DNF5)
    sudo dnf group install -y multimedia \
        --setopt="install_weak_deps=False" \
        --exclude=PackageKit-gstreamer-plugin

    # Aceleração de vídeo por hardware para GPU AMD (64-bit e 32-bit para Steam/Wine)
    sudo dnf install -y --allowerasing \
        mesa-va-drivers-freeworld \
        mesa-va-drivers-freeworld.i686 \
        libva-utils

    if ! rpm -q mesa-vulkan-drivers-freeworld &>/dev/null; then
        if rpm -q mesa-vulkan-drivers &>/dev/null; then
            sudo dnf swap -y mesa-vulkan-drivers mesa-vulkan-drivers-freeworld --allowerasing
        else
            sudo dnf install -y --allowerasing mesa-vulkan-drivers-freeworld
        fi
    fi

    if ! rpm -q mesa-vulkan-drivers-freeworld.i686 &>/dev/null; then
        if rpm -q mesa-vulkan-drivers.i686 &>/dev/null; then
            sudo dnf swap -y mesa-vulkan-drivers.i686 mesa-vulkan-drivers-freeworld.i686 --allowerasing
        else
            sudo dnf install -y --allowerasing mesa-vulkan-drivers-freeworld.i686
        fi
    fi
}

_step_02_repo_docker() {
    sudo dnf config-manager addrepo --overwrite \
        --from-repofile=https://download.docker.com/linux/fedora/docker-ce.repo
}

_step_02_repo_tailscale() {
    sudo dnf config-manager addrepo --overwrite \
        --from-repofile=https://pkgs.tailscale.com/stable/fedora/tailscale.repo
}

_step_02_repo_terra() {
    # Documentação oficial do Fyra Labs Terra para DNF5 (apenas habilita o repo)
    if ! rpm -q terra-release &>/dev/null; then
        sudo dnf install -y --nogpgcheck \
            --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
            terra-release
    fi

    # O Terra também publica discord, steam, yazi, ghostty etc. com versões diferentes.
    # Prioridade menor (número maior que o padrão 99) faz o DNF preferir Fedora,
    # RPM Fusion e COPRs quando o pacote existe nos dois; pacotes exclusivos do
    # Terra continuam instaláveis normalmente.
    sudo dnf config-manager setopt terra.priority=100
}

_step_02_repo_artcraft() {
    # Repositório oficial RPM do ArtCraft (apenas habilita o repo)
    sudo dnf config-manager addrepo --overwrite \
        --from-repofile=https://getartcraft.com/rpm/artcraft.repo
}

_step_02_coprs() {
    # yazi: COPR indicado na documentação oficial do Yazi (também fornece o resvg)
    # lazygit já está nos repositórios oficiais do Fedora (não precisa de COPR)
    sudo dnf copr enable -y lihaohong/yazi

    # atim/lazydocker às vezes atrasa builds em versões novas do Fedora;
    # se indisponível, a Etapa 06 instala o binário oficial do GitHub automaticamente.
    sudo dnf copr enable -y atim/lazydocker || return 2
}

step_02_run() {
    run_task "Habilitando RPM Fusion (Free/Nonfree) e OpenH264" _step_02_rpmfusion
    run_task "Configurando codecs multimídia e aceleração de vídeo AMD" _step_02_codecs_amd
    run_task "Adicionando repositório oficial do Docker" _step_02_repo_docker
    run_task "Adicionando repositório oficial do Tailscale" _step_02_repo_tailscale
    run_task "Adicionando repositório Terra (Fyra Labs)" _step_02_repo_terra
    run_task "Adicionando repositório RPM do ArtCraft" _step_02_repo_artcraft
    local copr_rc
    run_task_soft "Habilitando COPRs (yazi, lazydocker)" _step_02_coprs
    copr_rc=$?
    if [[ "$copr_rc" -eq 2 ]]; then
        warn_task "COPR lazydocker" "atim/lazydocker indisponível para este Fedora; fallback via GitHub será usado na Etapa 06."
    elif [[ "$copr_rc" -ne 0 ]]; then
        return "$copr_rc"
    fi
}
