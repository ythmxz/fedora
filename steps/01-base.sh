#!/usr/bin/env bash
# ==============================================================================
# Etapa 01 — Sistema Base (Diretórios, DNF, GRUB e Atualização)
# ==============================================================================

STEP_01_TITLE="Sistema Base (Diretórios, DNF, GRUB e Atualização)"

_step_01_user_dirs() {
    sudo dnf install -y xdg-user-dirs
    xdg-user-dirs-update

    local videos_dir pictures_dir
    videos_dir="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Videos")"
    pictures_dir="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")"

    mkdir -p \
        "$HOME/Projects" \
        "$HOME/.local/bin" \
        "$HOME/.local/scripts" \
        "$videos_dir/OBS" \
        "$pictures_dir/Wallpapers" \
        "$HOME/Godot/projects" \
        "$HOME/Godot/versions" \
        "$HOME/Godot/templates"
}

_step_01_dnf_conf() {
    sudo mkdir -p /etc/dnf
    sudo tee /etc/dnf/dnf.conf > /dev/null <<'EOF'
[main]
defaultyes=True
fastestmirror=True
max_parallel_downloads=10
skip_unavailable=True
EOF

    # dnf5-plugins fornece `dnf config-manager` e `dnf copr` (não vêm garantidos no Everything minimal)
    sudo dnf install -y dnf5-plugins
}

_step_01_grub() {
    local grub_file="/etc/default/grub"

    if [[ -f "$grub_file" && ! -f "${grub_file}.setup-bak" ]]; then
        sudo cp "$grub_file" "${grub_file}.setup-bak"
    fi

    # Mantém a configuração do PC atual e preserva GRUB_CMDLINE_LINUX existente
    # (importante para parâmetros do instalador como LUKS/resume).
    set_grub_var "GRUB_TIMEOUT" "5"
    set_grub_var "GRUB_DEFAULT" "saved"
    set_grub_var "GRUB_DISABLE_SUBMENU" "true"
    set_grub_var "GRUB_TERMINAL_OUTPUT" '"gfxterm"'
    set_grub_var "GRUB_GFXMODE" '"1920x1080,1024x768,auto"'
    set_grub_var "GRUB_GFXPAYLOAD_LINUX" '"keep"'
    set_grub_var "GRUB_DISABLE_RECOVERY" '"true"'
    set_grub_var "GRUB_ENABLE_BLSCFG" "true"

    if ! sudo grep -qE '^GRUB_CMDLINE_LINUX=' "$grub_file" 2>/dev/null; then
        set_grub_var "GRUB_CMDLINE_LINUX" '"rhgb quiet"'
    fi

    # No Fedora 34+, /boot/grub2/grub.cfg é unificado para BIOS e UEFI
    sudo grub2-mkconfig -o /boot/grub2/grub.cfg
}

_step_01_system_upgrade() {
    sudo dnf upgrade -y --refresh
}

step_01_run() {
    run_task "Configurando diretórios do usuário (Projects, OBS, Wallpapers, Godot)" _step_01_user_dirs
    run_task "Aplicando otimizações do DNF e instalando dnf5-plugins" _step_01_dnf_conf
    run_task "Configurando GRUB (resolução gfxterm) e regenerando grub.cfg" _step_01_grub
    run_task "Atualizando repositórios e pacotes do sistema" _step_01_system_upgrade
}
