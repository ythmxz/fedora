# Fedora Post-Install Setup (PC & Notebook)

Sistema modular de configuração pós-instalação para **Fedora Everything** (100% AMD CPU/GPU), compartilhado entre **PC** e **Notebook**, com progresso visual em checklist, log completo por execução e retomada automática após falhas.

## Uso

```bash
# Instalação completa no Notebook
./setup.sh --notebook

# Instalação completa no PC (ativa YARG, Clone Hero Chart Manager e davincibox)
./setup.sh --pc

# Listar todas as etapas disponíveis
./setup.sh --list

# Retomar exatamente da última etapa que falhou
./setup.sh --resume

# Rodar a partir de uma etapa específica
./setup.sh --pc --from 4

# Rodar apenas etapas pontuais
./setup.sh --only 5
./setup.sh --only 4,8

# Modo verboso (mostra toda a saída dos comandos em tempo real)
./setup.sh --pc --verbose
```

## Estrutura

```text
.
├── setup.sh                  # Orquestrador principal (CLI, perfis, retomada)
├── configs/
│   └── maple-mono-config.json # Configuração do build customizado da Maple Mono NF
├── lib/
│   ├── ui.sh                 # Checklist dinâmica no terminal e logs
│   └── common.sh             # Helpers (sudo keep-alive, GitHub releases, GRUB, estado)
├── scripts/
│   └── wallhaven-sync.sh     # Script standalone de sync de coleções do Wallhaven
├── steps/
│   ├── 01-base.sh            # Diretórios do usuário, DNF + dnf5-plugins, GRUB e upgrade do sistema
│   ├── 02-repos.sh           # RPM Fusion, codecs/aceleração AMD, Docker, Tailscale, Terra, ArtCraft, COPRs
│   ├── 03-packages.sh        # Pacotes DNF (base, deps do `dms doctor`, dev, cli + Yazi previews, desktop + LibreOffice + Discord RPM) e RPMs externos (DBeaver, GOLEM)
│   ├── 04-services.sh        # Docker, PostgreSQL, Tailscale, serviços DMS (`oo7-daemon`), i2c, Bluetooth off no boot, SSH, Firewall (`kdeconnect`), Git e Zsh
│   ├── 05-fonts-theme.sh     # Cobertura Unicode completa (Noto All + CJK + Emoji CBDT), fontes populares, Nerd Fonts, Monocraft, Comic Mono, Maple Mono NF Custom e cursores Notwaita
│   ├── 06-dev-tools.sh       # Rust, Starship, Zed, Antigravity CLI (`agy`), jless (`cargo`), app itch.io + Butler no PATH, davincibox (PC)
│   ├── 07-apps.sh            # Flatpaks, Spicetify (+ Marketplace e listening-stats), AppImages e integração do YARC Launcher (PC)
│   └── 08-desktop.sh         # Dux (Niri + Ghostty), dux-edit, plugins opcionais do DMS, DotFiles via GNU Stow (`--no-folding`) e limpeza final
└── legacy/
    └── setup.sh              # Backup do script monolítico original
```

## Personalizando fontes

Edite `steps/05-fonts-theme.sh` (`DNF_EXTRA_FONTS`, `NERD_FONTS` e `ENABLE_MAPLE_MONO_CUSTOM`) e execute:

```bash
./setup.sh --only 5
```

## Logs e estado

- Logs completos: `~/.local/state/fedora-setup/setup-YYYYMMDD-HHMMSS.log`
- Estado da última falha (usado pelo `--resume`): `~/.local/state/fedora-setup/state.env`
