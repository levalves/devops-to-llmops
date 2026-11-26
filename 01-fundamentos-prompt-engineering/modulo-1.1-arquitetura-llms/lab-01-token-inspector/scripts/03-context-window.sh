#!/usr/bin/env bash
# Experimento 3 — Janela de contexto e truncamento silencioso.
# Coloca a causa raiz ("agulha") no INÍCIO de um log grande ("palheiro")
# e pergunta por ela com janelas de tamanhos diferentes (num_ctx).
source "$(dirname "$0")/lib.sh"

HAYSTACK="$OUT_DIR/big-incident.log"
{
  echo "2026-11-26T09:00:00Z CRITICAL change CHG-4471 aplicou limits.memory=512Mi no deployment payments-api (antes 2Gi). Autor: pipeline-release-77."
  # ~400 linhas de ruído realista (~14K tokens)
  for i in $(seq 1 400); do
    printf '2026-11-26T09:%02d:%02dZ INFO  ingress-nginx GET /healthz 200 %dms upstream=10.42.%d.%d:8080 req_id=%s\n' \
      $((i/60 % 60)) $((i % 60)) $((RANDOM % 40)) $((RANDOM % 8)) $((RANDOM % 250)) "$(printf '%08x' $RANDOM$RANDOM)"
  done
} > "$HAYSTACK"

QUESTION="Pergunta: qual change (ID CHG-xxxx) alterou o limite de memória do payments-api, e para qual valor? Se a informação não estiver no log, responda exatamente: NAO ENCONTRADO."
PROMPT_FILE="$OUT_DIR/big-incident.prompt"
printf '%s\n\n%s\n' "$(cat "$HAYSTACK")" "$QUESTION" > "$PROMPT_FILE"

printf '%-8s %-16s %s\n' "num_ctx" "tokens lidos" "resposta"
for ctx in 2048 16384; do
  resp=$(ollama_generate "$(jq -n --arg m "$OLLAMA_MODEL" --rawfile p "$PROMPT_FILE" --argjson c "$ctx" \
      '{model:$m, prompt:$p, stream:false, options:{num_ctx:$c, temperature:0, num_predict:80}}')")
  printf '%-8s %-16s %s\n' "$ctx" "$(jq '.prompt_eval_count' <<<"$resp")" \
    "$(jq -r '.response' <<<"$resp" | tr '\n' ' ' | cut -c1-120)"
done

echo
echo "Observe: com num_ctx=2048 o Ollama descarta o INÍCIO do prompt sem erro (veja: docker logs trilha-ollama | grep -i trunc)."
echo "A agulha some e o modelo responde NAO ENCONTRADO (ou alucina). APIs gerenciadas retornam HTTP 400 em vez disso."
