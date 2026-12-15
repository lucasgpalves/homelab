#!/usr/bin/env bash
# Gera nginx/compose.networks.yaml a partir de PROXY_NETWORKS (lista espaço-separada).
# Anexa o container nginx às *-proxy-net dos upstreams (migração gradual fora da homelab-net).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT="${REPO_ROOT}/nginx/compose.networks.yaml"

if [[ -z "${PROXY_NETWORKS:-}" ]]; then
  # Fragmento vazio: nginx fica só com as redes do compose.yaml (ex.: homelab-net).
  cat > "${OUT}" <<'EOF'
# Gerado por scripts/generate-networks-proxy.sh — não editar.
# PROXY_NETWORKS vazio — nenhum *-proxy-net extra.
services: {}
networks: {}
EOF
  echo "Gerado ${OUT} (PROXY_NETWORKS vazio)"
  exit 0
fi

{
  echo "# Gerado por scripts/generate-networks-proxy.sh — não editar."
  echo "# Fonte: PROXY_NETWORKS=${PROXY_NETWORKS}"
  echo "services:"
  echo "  nginx:"
  echo "    networks:"
  for net in ${PROXY_NETWORKS}; do
    echo "      - ${net}"
  done
  echo
  echo "networks:"
  for net in ${PROXY_NETWORKS}; do
    echo "  ${net}:"
    echo "    external: true"
  done
} > "${OUT}"

echo "Gerado ${OUT} (${PROXY_NETWORKS})"
