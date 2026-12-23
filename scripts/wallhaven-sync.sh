#!/usr/bin/env bash
# ==============================================================================
# scripts/wallhaven-sync.sh — Sincroniza uma coleção do Wallhaven via API v1
# ==============================================================================

set -eo pipefail

USERNAME=""
COLLECTION_ID=""
OUT_DIR="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Wallpapers"
API_KEY="${WALLHAVEN_API_KEY:-}"
PURITY=""
DRY_RUN=0

show_help() {
    cat <<'EOF'
Uso: ./scripts/wallhaven-sync.sh -u <usuario> -c <id_ou_url> [opções]

Opções:
  -u, --user <usuario>         Nome de usuário no Wallhaven (obrigatório)
  -c, --collection <id|url>    ID da coleção ou URL (ex.: 2298026) (obrigatório)
  -o, --out <diretorio>        Pasta de destino (padrão: ~/Pictures/Wallpapers)
  -k, --api-key <chave>        API key do Wallhaven (ou use env WALLHAVEN_API_KEY
                               ou arquivo ~/.config/wallhaven/api-key)
      --purity <bitmask>       Filtro purity (100=SFW, 110=SFW+Sketchy, 111=Tudo)
      --dry-run                Lista quantos itens serão baixados sem fazer download
  -h, --help                   Exibe esta ajuda

Exemplo:
  WALLHAVEN_API_KEY="sua_chave" ./scripts/wallhaven-sync.sh \
    -u ythmxz -c 2298026 -o ~/Pictures/Wallpapers/api-test
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -u|--user) USERNAME="$2"; shift 2 ;;
        -c|--collection) COLLECTION_ID="$2"; shift 2 ;;
        -o|--out) OUT_DIR="$2"; shift 2 ;;
        -k|--api-key) API_KEY="$2"; shift 2 ;;
        --purity) PURITY="$2"; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        -h|--help) show_help; exit 0 ;;
        *) echo "Erro: opção desconhecida '$1'" >&2; exit 1 ;;
    esac
done

# Extrai apenas o ID numérico caso tenha sido passada uma URL completa
COLLECTION_ID="${COLLECTION_ID%/}"
COLLECTION_ID="${COLLECTION_ID##*/}"

if [[ -z "$USERNAME" || -z "$COLLECTION_ID" ]]; then
    echo "Erro: informe --user e --collection. Use --help para ajuda." >&2
    exit 1
fi

if [[ ! "$COLLECTION_ID" =~ ^[0-9]+$ ]]; then
    echo "Erro: ID de coleção inválido: '$COLLECTION_ID'" >&2
    exit 1
fi

if [[ -z "$API_KEY" && -r "$HOME/.config/wallhaven/api-key" ]]; then
    API_KEY="$(tr -d '[:space:]' < "$HOME/.config/wallhaven/api-key")"
fi

if [[ -z "$PURITY" ]]; then
    if [[ -n "$API_KEY" ]]; then
        PURITY="111"
    else
        PURITY="100"
    fi
fi

for cmd in curl jq; do
    if ! command -v "$cmd" &>/dev/null; then
        echo "Erro: comando obrigatório '$cmd' não encontrado." >&2
        exit 1
    fi
done

mkdir -p "$OUT_DIR"

curl_headers=()
if [[ -n "$API_KEY" ]]; then
    curl_headers=(-H "X-API-Key: $API_KEY")
fi

fetch_page() {
    local page="$1"
    local url="https://wallhaven.cc/api/v1/collections/${USERNAME}/${COLLECTION_ID}?page=${page}&purity=${PURITY}"
    curl -fsSL "${curl_headers[@]}" "$url"
}

echo "==> Consultando coleção ${USERNAME}/${COLLECTION_ID} (destino: ${OUT_DIR})..."
first_json="$(fetch_page 1)"

if echo "$first_json" | jq -e '.error' &>/dev/null; then
    echo "Erro da API Wallhaven: $(echo "$first_json" | jq -r '.error')" >&2
    exit 1
fi

total="$(echo "$first_json" | jq -r '.meta.total // 0')"
last_page="$(echo "$first_json" | jq -r '.meta.last_page // 1')"

echo "==> Total na coleção: ${total} wallpaper(s) em ${last_page} página(s)."

if [[ "$total" -eq 0 ]]; then
    echo "Nenhum wallpaper encontrado."
    exit 0
fi

downloaded=0
skipped=0
failed=0
index=0

process_page_json() {
    local json="$1"
    local img_url
    while IFS= read -r img_url; do
        [[ -z "$img_url" ]] && continue
        index=$((index + 1))
        local filename
        filename="$(basename "$img_url")"
        local dest="$OUT_DIR/$filename"

        if [[ -s "$dest" ]]; then
            skipped=$((skipped + 1))
            printf '  [%d/%d] ⊘ %s (já existe)\n' "$index" "$total" "$filename"
            continue
        fi

        if [[ "$DRY_RUN" -eq 1 ]]; then
            printf '  [%d/%d] ➜ %s (baixaria)\n' "$index" "$total" "$filename"
            continue
        fi

        if curl -fsSL "$img_url" -o "${dest}.part"; then
            mv "${dest}.part" "$dest"
            downloaded=$((downloaded + 1))
            printf '  [%d/%d] ✓ %s\n' "$index" "$total" "$filename"
        else
            rm -f "${dest}.part"
            failed=$((failed + 1))
            printf '  [%d/%d] ✗ %s (falhou)\n' "$index" "$total" "$filename" >&2
        fi
        sleep 0.2
    done < <(printf '%s' "$json" | jq -r '.data[]?.path // empty')
}

process_page_json "$first_json"

for ((page = 2; page <= last_page; page++)); do
    # Respeita o limite de 45 req/min da API do Wallhaven
    sleep 1.5
    page_json="$(fetch_page "$page")"
    process_page_json "$page_json"
done

echo ""
echo "==> Concluído! Baixados: ${downloaded} | Pulados: ${skipped} | Falhas: ${failed}"
if [[ "$failed" -gt 0 ]]; then
    exit 1
fi
