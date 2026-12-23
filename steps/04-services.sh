#!/usr/bin/env bash
# ==============================================================================
# Etapa 04 — Serviços, Permissões, Bluetooth, SSH, Firewall e Shell
# ==============================================================================

STEP_04_TITLE="Serviços, Rede, Bluetooth, SSH e Shell"

_step_04_docker() {
    sudo systemctl enable --now docker
    sudo usermod -aG docker "$USER"
}

_step_04_postgresql() {
    # Documentação oficial do Fedora para inicialização do cluster PostgreSQL
    if ! sudo test -f /var/lib/pgsql/data/PG_VERSION; then
        sudo postgresql-setup --initdb --unit postgresql
    fi
    sudo systemctl enable --now postgresql
}

_step_04_tailscale() {
    sudo systemctl enable --now tailscaled.service
}

_step_04_dms_services() {
    sudo systemctl enable --now accounts-daemon.service
    sudo systemctl enable --now power-profiles-daemon.service

    # Secret Service (org.freedesktop.secrets) no Fedora 45+: oo7-daemon
    if systemctl --user status &>/dev/null; then
        systemctl --user enable --now oo7-daemon.service || true
    else
        systemctl --user enable oo7-daemon.service 2>/dev/null || true
    fi
}

_step_04_i2c() {
    # Módulo i2c-dev e permissões sem root para controle de brilho externo (DDC/CI)
    sudo groupadd -f i2c
    sudo usermod -aG i2c "$USER"
    echo "i2c-dev" | sudo tee /etc/modules-load.d/i2c-dev.conf > /dev/null
    sudo modprobe i2c-dev 2>/dev/null || true
    sudo tee /etc/udev/rules.d/99-i2c.rules > /dev/null <<'EOF'
KERNEL=="i2c-[0-9]*", GROUP="i2c", MODE="0660"
EOF
    sudo udevadm control --reload-rules
    sudo udevadm trigger --subsystem-match=i2c-dev 2>/dev/null || true
}

_step_04_bluetooth_off_boot() {
    local bt_conf="/etc/bluetooth/main.conf"

    if [[ ! -f "$bt_conf" ]]; then
        sudo mkdir -p /etc/bluetooth
        sudo tee "$bt_conf" > /dev/null <<'EOF'
[Policy]
AutoEnable=false
EOF
        return 0
    fi

    if sudo grep -qE '^#?\s*AutoEnable\s*=' "$bt_conf"; then
        sudo sed -i -E 's|^#?\s*AutoEnable\s*=.*|AutoEnable=false|' "$bt_conf"
    elif sudo grep -qE '^\[Policy\]' "$bt_conf"; then
        sudo sed -i '/^\[Policy\]/a AutoEnable=false' "$bt_conf"
    else
        printf '\n[Policy]\nAutoEnable=false\n' | sudo tee -a "$bt_conf" > /dev/null
    fi
}

_step_04_ssh() {
    # Cliente SSH (~/.ssh/config sem sobrescrever se já existir)
    mkdir -p "$HOME/.ssh/sockets"
    chmod 700 "$HOME/.ssh"

    if [[ ! -f "$HOME/.ssh/config" ]]; then
        cat > "$HOME/.ssh/config" <<'EOF'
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

    # Servidor SSH: drop-in 10- para vencer os padrões do Fedora (50-redhat.conf)
    # Login por senha só é bloqueado se já existir chave em ~/.ssh/authorized_keys
    local sshd_dropin="/etc/ssh/sshd_config.d/10-setup-hardening.conf"
    {
        echo "# Gerado pelo fedora setup"
        echo "PermitRootLogin no"
        echo "MaxAuthTries 3"
        echo "LoginGraceTime 30"
        echo "X11Forwarding no"
        echo "ClientAliveInterval 60"
        echo "ClientAliveCountMax 3"
        if [[ -s "$HOME/.ssh/authorized_keys" ]]; then
            echo "PasswordAuthentication no"
            echo "KbdInteractiveAuthentication no"
        fi
    } | sudo tee "$sshd_dropin" > /dev/null

    if sudo sshd -t; then
        sudo systemctl enable sshd
        sudo systemctl reload-or-restart sshd
    else
        sudo rm -f "$sshd_dropin"
        echo "Configuração do sshd inválida; drop-in removido." >&2
        return 1
    fi
}

_step_04_firewall() {
    sudo systemctl enable --now firewalld
    sudo firewall-cmd --permanent --add-service=ssh
    sudo firewall-cmd --permanent --add-service=mosh
    sudo firewall-cmd --permanent --add-service=kdeconnect
    sudo firewall-cmd --reload
}

_step_04_git_and_xcompose() {
    git config --global init.defaultBranch main

    # Garante cedilha (ç/Ç) em sistemas com locale en_US.UTF-8 + teclado US Intl
    if [[ ! -f "$HOME/.XCompose" ]]; then
        cat > "$HOME/.XCompose" <<'EOF'
include "%L"

<dead_acute> <c> : "ç" ccedilla
<dead_acute> <C> : "Ç" Ccedilla
EOF
    fi
}

_step_04_default_shell() {
    local zsh_path
    zsh_path="$(command -v zsh || true)"

    if [[ -z "$zsh_path" ]]; then
        echo "zsh não encontrado no PATH." >&2
        return 1
    fi

    local current_shell
    current_shell="$(getent passwd "$USER" | cut -d: -f7)"
    if [[ "$current_shell" != "$zsh_path" ]]; then
        sudo usermod -s "$zsh_path" "$USER"
    fi
}

step_04_run() {
    run_task "Habilitando Docker e adicionando usuário ao grupo" _step_04_docker
    run_task "Inicializando e habilitando PostgreSQL" _step_04_postgresql
    run_task "Habilitando serviço Tailscale" _step_04_tailscale
    run_task "Habilitando serviços auxiliares do DMS (accounts, power, keyring)" _step_04_dms_services
    run_task "Configurando módulo i2c-dev e regras udev (brilho externo)" _step_04_i2c
    run_task "Configurando Bluetooth para iniciar desligado (AutoEnable=false)" _step_04_bluetooth_off_boot
    run_task "Configurando SSH (cliente, hardening e sshd)" _step_04_ssh
    run_task "Habilitando firewalld (SSH, Mosh e KDE Connect)" _step_04_firewall
    run_task "Configurando Git padrão e ~/.XCompose (acentos/cedilha)" _step_04_git_and_xcompose
    run_task "Definindo Zsh como shell padrão do usuário" _step_04_default_shell

    if [[ ! -s "$HOME/.ssh/authorized_keys" ]]; then
        add_post_note "SSH: adicione suas chaves em ~/.ssh/authorized_keys e rode './setup.sh --only 4' para desativar o login por senha."
    fi
}
