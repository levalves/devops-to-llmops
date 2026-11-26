#!/usr/bin/env bash
# Experimento 1 — Tokens como unidade de capacidade e custo.
# Mede quantos tokens cada tipo de texto consome em dois tokenizers diferentes
# (Llama local vs. Claude) e estima o custo de enviar esses logs para a API.
source "$(dirname "$0")/lib.sh"

# Textos de comparação: mesmo "conteúdo", formas diferentes
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
echo "The payments service is down because the pods ran out of memory." > "$TMP/frase-en.txt"
echo "O serviço de pagamentos caiu porque os pods ficaram sem memória." > "$TMP/frase-pt.txt"
echo '{"service":"payments","status":"down","cause":"OOMKilled","pod_uid":"3f2a9c1e-8b4d-4e6f-a1c2-9d8e7f6a5b4c"}' > "$TMP/evento.json"

FILES=("$TMP/frase-en.txt" "$TMP/frase-pt.txt" "$TMP/evento.json" \
       "$LAB_DIR/samples/nginx-error.log" "$LAB_DIR/samples/k8s-incident.log")

title "Contagem de tokens por arquivo"
printf '%-20s %8s %10s %12s %10s\n' "arquivo" "chars" "llama" "claude" "chars/tok"
for f in "${FILES[@]}"; do
  chars=$(wc -m < "$f")

  # Ollama: num_predict=1 gera só 1 token; prompt_eval_count = tokens da entrada.
  # raw=true desliga o template de chat, para contar só o texto.
  llama=$(ollama_generate "$(jq -n --arg m "$OLLAMA_MODEL" --rawfile p "$f" \
      '{model:$m, prompt:$p, raw:true, stream:false, options:{num_predict:1}}')" \
    | jq '.prompt_eval_count')

  claude="-"
  if has_anthropic; then
    # count_tokens é gratuito e usa o tokenizer real do modelo.
    # Inclui alguns tokens de overhead do formato de mensagem.
    claude=$(anthropic_post /v1/messages/count_tokens "$(jq -n --arg m "$ANTHROPIC_MODEL" --rawfile c "$f" \
        '{model:$m, messages:[{role:"user", content:$c}]}')" | jq '.input_tokens')
  fi
  ratio=$(awk -v c="$chars" -v t="$llama" 'BEGIN{printf "%.2f", c/t}')
  printf '%-20s %8s %10s %12s %10s\n' "$(basename "$f")" "$chars" "$llama" "$claude" "$ratio"
done

if has_anthropic; then
  title "Projeção FinOps: enviar o k8s-incident.log 10.000x/mês ao $ANTHROPIC_MODEL"
  tok=$(anthropic_post /v1/messages/count_tokens "$(jq -n --arg m "$ANTHROPIC_MODEL" \
      --rawfile c "$LAB_DIR/samples/k8s-incident.log" '{model:$m, messages:[{role:"user", content:$c}]}')" \
    | jq '.input_tokens')
  # Suposição: resposta de triagem com ~300 tokens de saída
  per_req=$(cost_usd "$tok" 300)
  echo "Entrada: $tok tokens | Saída estimada: 300 tokens | Custo/request: \$$per_req"
  awk -v c="$per_req" 'BEGIN{printf "Custo mensal estimado: $%.2f\n", c*10000}'
else
  warn "Sem ANTHROPIC_API_KEY: coluna 'claude' e projeção de custo puladas."
fi

echo
echo "Observe: PT gasta mais tokens que EN; UUIDs/IPs/timestamps derrubam a razão chars/token;"
echo "e tokenizers diferentes dão números diferentes para o MESMO texto."
