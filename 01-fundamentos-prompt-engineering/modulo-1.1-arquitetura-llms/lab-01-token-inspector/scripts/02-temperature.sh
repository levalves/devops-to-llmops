#!/usr/bin/env bash
# Experimento 2 — Hiperparâmetros de sampling (temperature, seed).
# Roda a MESMA triagem de incidente várias vezes com temperaturas diferentes
# e mostra a variação das respostas.
source "$(dirname "$0")/lib.sh"

RUNS="${RUNS:-3}"
PROMPT="Você é um SRE. Classifique a severidade do incidente abaixo em UMA palavra (SEV1, SEV2 ou SEV3) seguida de uma frase curta de justificativa.

$(cat "$LAB_DIR/samples/k8s-incident.log")"

run() { # run <temperature> [seed]
  local opts
  opts=$(jq -n --argjson t "$1" --arg s "${2:-}" \
    '{temperature:$t, num_predict:60} + (if $s=="" then {} else {seed:($s|tonumber)} end)')
  ollama_generate "$(jq -n --arg m "$OLLAMA_MODEL" --arg p "$PROMPT" --argjson o "$opts" \
      '{model:$m, prompt:$p, stream:false, options:$o}')" \
    | jq -r '.response' | tr '\n' ' ' | cut -c1-140
}

for t in 0 0.7 1.5; do
  title "temperature=$t ($RUNS execuções)"
  for i in $(seq 1 "$RUNS"); do echo "  [$i] $(run "$t")"; done
done

title "temperature=1.5 com seed fixa (42) — reprodutível?"
for i in $(seq 1 "$RUNS"); do echo "  [$i] $(run 1.5 42)"; done

if has_anthropic; then
  title "Mesma ideia no $ANTHROPIC_MODEL: enviar temperature (erro ESPERADO)"
  anthropic_post /v1/messages "$(jq -n --arg m "$ANTHROPIC_MODEL" \
      '{model:$m, max_tokens:100, temperature:0, messages:[{role:"user", content:"ping"}]}')" \
    | jq '{type, error: .error.message}'
  echo "→ Em modelos de raciocínio atuais o controle é por 'effort' + prompt, não por sampling."
fi
