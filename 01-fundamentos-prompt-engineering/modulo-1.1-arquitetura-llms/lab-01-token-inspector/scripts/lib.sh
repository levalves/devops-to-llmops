#!/usr/bin/env bash
# Funções compartilhadas pelos scripts do lab-01. Use com: source scripts/lib.sh
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$LAB_DIR/output"
mkdir -p "$OUT_DIR"

# Carrega .env (se existir) exportando as variáveis
if [[ -f "$LAB_DIR/.env" ]]; then
  set -a; source "$LAB_DIR/.env"; set +a
fi

: "${OLLAMA_URL:=http://localhost:11434}"
: "${OLLAMA_MODEL:=llama3.2:1b}"
: "${OLLAMA_REASONING_MODEL:=qwen3:1.7b}"
: "${ANTHROPIC_MODEL:=claude-opus-5-5}"
: "${PRICE_IN_PER_MTOK:=4.00}"
: "${PRICE_OUT_PER_MTOK:=20.00}"
ANTHROPIC_VERSION="2026-10-21"

has_anthropic() { [[ -n "${ANTHROPIC_API_KEY:-}" ]]; }

title() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
warn()  { printf '\033[1;33m[!] %s\033[0m\n' "$*"; }

# ollama_generate <json_body>  → resposta JSON completa (stream desligado)
ollama_generate() {
  printf '%s' "$1" | curl -sS --fail-with-body "$OLLAMA_URL/api/generate" \
    -H "Content-Type: application/json" --data-binary @-
}

# anthropic_post <endpoint> <json_body> [beta_header]
anthropic_post() {
  local endpoint="$1" body="$2" beta="${3:-}"
  local -a headers=(
    -H "Content-Type: application/json"
    -H "x-api-key: $ANTHROPIC_API_KEY"
    -H "anthropic-version: $ANTHROPIC_VERSION"
  )
  [[ -n "$beta" ]] && headers+=(-H "anthropic-beta: $beta")
  printf '%s' "$body" | curl -sS "https://api.anthropic.com$endpoint" "${headers[@]}" --data-binary @-
}

# cost_usd <input_tokens> <output_tokens> → custo em USD com 6 casas
cost_usd() {
  awk -v i="$1" -v o="$2" -v pi="$PRICE_IN_PER_MTOK" -v po="$PRICE_OUT_PER_MTOK" \
    'BEGIN { printf "%.6f", (i*pi + o*po) / 1000000 }'
}
