#!/usr/bin/env bash
# Gera db/compose.networks.yaml a partir de DB_NETWORKS (lista espaço-separada).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT="${REPO_ROOT}/db/compose.networks.yaml"

if [[ -z "${DB_NETWORKS:-}" ]]; then
  echo "ERRO: DB_NETWORKS vazio — defina no .env da raiz (ex.: gitea-db-net zabbix-db-net)." >&2
  exit 1
fi

{
  echo "# Gerado por scripts/generate-networks-database.sh — não editar."
  echo "# Fonte: DB_NETWORKS=${DB_NETWORKS}"
  echo "services:"
  echo "  db:"
  echo "    networks:"
  for net in ${DB_NETWORKS}; do
    echo "      - ${net}"
  done
  echo
  echo "networks:"
  for net in ${DB_NETWORKS}; do
    echo "  ${net}:"
    echo "    external: true"
  done
} > "${OUT}"

echo "Gerado ${OUT} (${DB_NETWORKS})"
