#!/usr/bin/env bash
# Experimento 4 — Modelos de raciocínio: qualidade vs. custo.
# Com ANTHROPIC_API_KEY: compara effort=low vs effort=high numa análise de causa raiz.
# Sem chave: usa um modelo local de raciocínio (qwen3) com think=true.
source "$(dirname "$0")/lib.sh"

TASK="Você é um SRE sênior. Correlacione os dois logs e responda em até 5 linhas:
1) causa raiz provável; 2) cadeia de efeitos; 3) uma ação imediata de mitigação.

<nginx_log>
$(cat "$LAB_DIR/samples/nginx-error.log")
</nginx_log>

<k8s_events>
$(cat "$LAB_DIR/samples/k8s-incident.log")
</k8s_events>"

if has_anthropic; then
  printf '%-7s %-10s %-10s %-12s %-10s %s\n' "effort" "in_tok" "out_tok" "custo_usd" "tempo_s" "stop_reason"
  for effort in low high; do
    body=$(jq -n --arg m "$ANTHROPIC_MODEL" --arg t "$TASK" --arg e "$effort" '{
      model: $m,
      max_tokens: 16000,
      thinking: {type: "adaptive", display: "summarized"},
      output_config: {effort: $e},
      fallbacks: "default",
      messages: [{role: "user", content: $t}]
    }')
    start=$(date +%s.%N)
    # Beta de fallback: se um classificador recusar, a API reencaminha a outro modelo
    resp=$(anthropic_post /v1/messages "$body" "server-side-fallback-2026-07-01")
    elapsed=$(awk -v s="$start" -v e="$(date +%s.%N)" 'BEGIN{printf "%.1f", e-s}')
    echo "$resp" > "$OUT_DIR/reasoning-$effort.json"

    if [[ "$(jq -r '.type' <<<"$resp")" == "error" ]]; then
      warn "Erro da API: $(jq -r '.error.message' <<<"$resp")"; continue
    fi
    in_tok=$(jq '.usage.input_tokens' <<<"$resp")
    out_tok=$(jq '.usage.output_tokens' <<<"$resp")   # inclui tokens de pensamento
    printf '%-7s %-10s %-10s %-12s %-10s %s\n' "$effort" "$in_tok" "$out_tok" \
      "$(cost_usd "$in_tok" "$out_tok")" "$elapsed" "$(jq -r '.stop_reason' <<<"$resp")"
  done

  for effort in low high; do
    f="$OUT_DIR/reasoning-$effort.json"; [[ -f "$f" ]] || continue
    [[ "$(jq -r '.stop_reason' "$f")" == "refusal" ]] && { warn "effort=$effort recusado"; continue; }
    title "effort=$effort — resumo do raciocínio"
    jq -r '.content[] | select(.type=="thinking") | .thinking' "$f" | head -c 800; echo
    title "effort=$effort — resposta"
    jq -r '.content[] | select(.type=="text") | .text' "$f"
  done
else
  warn "Sem ANTHROPIC_API_KEY — usando modelo local de raciocínio: $OLLAMA_REASONING_MODEL"
  for think in false true; do
    resp=$(ollama_generate "$(jq -n --arg m "$OLLAMA_REASONING_MODEL" --arg p "$TASK" --argjson th "$think" \
        '{model:$m, prompt:$p, stream:false, think:$th, options:{temperature:0.2}}')")
    title "think=$think | tokens de saída: $(jq '.eval_count' <<<"$resp") | tempo: $(jq '.total_duration/1e9 | floor' <<<"$resp")s"
    [[ "$think" == true ]] && { echo "--- pensamento (trecho) ---"; jq -r '.thinking // ""' <<<"$resp" | head -c 800; echo; echo "--- resposta ---"; }
    jq -r '.response' <<<"$resp"
  done
fi

echo
echo "Observe: mais raciocínio = mais tokens de saída (cobrados) e mais latência. A resposta melhorou o suficiente para pagar a diferença?"
