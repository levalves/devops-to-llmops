#!/usr/bin/env bash
# Experimento 1b — Cada família de modelo tem o seu tokenizer.
# Tokeniza os MESMOS textos com:
#   - 2 gerações de tokenizer públicas (cl100k_base, o200k_base) → mostra ONDE o texto é quebrado e os IDs
#   - Llama 3 (Ollama local)                                    → só a contagem
#   - Claude (count_tokens, se houver chave)                   → só a contagem (o tokenizer não é público)
source "$(dirname "$0")/lib.sh"

TEXTS="$LAB_DIR/samples/tokenizer-texts.txt"
PY_IMAGE="python:3.12-slim"

title "Parte 1 — Onde cada tokenizer quebra o texto (container $PY_IMAGE)"
# Container descartável: monta scripts/ somente-leitura e um cache para os dicionários baixados.
mkdir -p "$OUT_DIR/tiktoken-cache"
docker run --rm \
  -v "$LAB_DIR/scripts:/lab:ro" \
  -v "$LAB_DIR/samples:/samples:ro" \
  -v "$OUT_DIR/tiktoken-cache:/cache" \
  -e TIKTOKEN_CACHE_DIR=/cache \
  -e PIP_DISABLE_PIP_VERSION_CHECK=1 \
  "$PY_IMAGE" sh -c "pip install -q --root-user-action=ignore tiktoken==0.8.0 && python -I /lab/tokenizer_compare.py /samples/tokenizer-texts.txt"

title "Parte 2 — Contagem do mesmo texto em 4 tokenizers"

# Overhead do formato de mensagem do Claude: contamos uma mensagem de 1 caractere e descontamos.
claude_base=0
if has_anthropic; then
  claude_base=$(anthropic_post /v1/messages/count_tokens "$(jq -n --arg m "$ANTHROPIC_MODEL" \
      '{model:$m, messages:[{role:"user", content:"."}]}')" | jq '.input_tokens - 1')
fi

count_tiktoken() { # tokens do texto em cada encoding, saída: "<cl100k> <o200k>"
  docker run --rm -v "$OUT_DIR/tiktoken-cache:/cache" -e TIKTOKEN_CACHE_DIR=/cache -e PIP_DISABLE_PIP_VERSION_CHECK=1 \
    -v "$TEXTS:/t.txt:ro" "$PY_IMAGE" sh -c "pip install -q --root-user-action=ignore tiktoken==0.8.0 && python -I -c '
import tiktoken
encs = [tiktoken.get_encoding(n) for n in (\"cl100k_base\", \"o200k_base\")]
for linha in open(\"/t.txt\", encoding=\"utf-8\").read().splitlines():
    if linha.strip():
        print(*[len(e.encode(linha)) for e in encs])
'"
}
mapfile -t TIK < <(count_tiktoken)

printf '%-48s %7s %7s %7s %7s\n' "texto" "cl100k" "o200k" "llama3" "claude"
i=0
while IFS= read -r linha; do
  [[ -z "${linha// }" ]] && continue
  read -r cl o2 <<<"${TIK[$i]}"

  # raw:true = sem template de chat. O Llama soma 1 token de início de sequência (<|begin_of_text|>), que descontamos.
  llama=$(ollama_generate "$(jq -n --arg m "$OLLAMA_MODEL" --arg p "$linha" \
      '{model:$m, prompt:$p, raw:true, stream:false, options:{num_predict:1}}')" | jq '.prompt_eval_count - 1')

  claude="-"
  if has_anthropic; then
    claude=$(anthropic_post /v1/messages/count_tokens "$(jq -n --arg m "$ANTHROPIC_MODEL" --arg c "$linha" \
        '{model:$m, messages:[{role:"user", content:$c}]}')" | jq --argjson b "$claude_base" '.input_tokens - $b')
  fi
  printf '%-48s %7s %7s %7s %7s\n' "${linha:0:48}" "$cl" "$o2" "$llama" "$claude"
  i=$((i+1))
done < "$TEXTS"

has_anthropic || warn "Sem ANTHROPIC_API_KEY: coluna 'claude' pulada."
echo
echo "Observe: mesmo texto, contagens diferentes. IDs de um tokenizer não significam nada para outro modelo."
echo "Contagens de llama3 e claude são aproximadas (descontado o overhead de início de sequência / formato de mensagem)."
echo "Estimar custo do Claude com tiktoken é ERRADO — use sempre o count_tokens do próprio provedor."
