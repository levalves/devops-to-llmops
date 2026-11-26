#!/usr/bin/env bash
# Sobe o Ollama e baixa os modelos locais usados no lab.
source "$(dirname "$0")/lib.sh"

title "Subindo Ollama"
if docker compose version >/dev/null 2>&1; then
  (cd "$LAB_DIR" && docker compose up -d)
else
  warn "Plugin 'docker compose' não encontrado — usando docker run equivalente"
  docker volume create ollama-data >/dev/null
  docker ps -a --format '{{.Names}}' | grep -qx trilha-ollama \
    && docker start trilha-ollama >/dev/null \
    || docker run -d --name trilha-ollama -p 11434:11434 \
         -v ollama-data:/root/.ollama -e OLLAMA_KEEP_ALIVE=10m \
         --restart unless-stopped ollama/ollama:0.12.6 >/dev/null
fi

title "Aguardando API em $OLLAMA_URL"
for _ in $(seq 1 30); do
  curl -sf "$OLLAMA_URL/api/version" >/dev/null && break
  sleep 1
done
curl -sf "$OLLAMA_URL/api/version" | jq .

for m in "$OLLAMA_MODEL" "$OLLAMA_REASONING_MODEL"; do
  title "Baixando modelo $m"
  docker exec trilha-ollama ollama pull "$m"
done

title "Modelos disponíveis"
curl -sf "$OLLAMA_URL/api/tags" | jq -r '.models[] | "\(.name)\t\(.details.parameter_size)\t\(.details.quantization_level)"'

has_anthropic && echo "ANTHROPIC_API_KEY: configurada" || warn "ANTHROPIC_API_KEY vazia: etapas da API serão puladas"
