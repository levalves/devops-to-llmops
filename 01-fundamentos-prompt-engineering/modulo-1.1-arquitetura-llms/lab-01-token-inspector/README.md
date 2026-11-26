# Lab 01 — Token Inspector

> **Módulo 1.1 · Arquitetura interna de LLMs.** Quatro experimentos de bancada que tratam o LLM como um serviço de infraestrutura: medir a **unidade de consumo** (tokens), testar a **configuração de runtime** (sampling), provocar **falha de capacidade** (janela de contexto) e comparar o **custo do raciocínio** (effort).

Tudo é feito com `bash` + `curl` + `jq` contra a API REST do Ollama (local, em Docker) e, opcionalmente, a API da Anthropic. Ainda sem Python: ele entra na Fase 2.

## Arquitetura do lab

```mermaid
flowchart LR
    subgraph Host["Host (bash + curl + jq)"]
        S1["01-tokens.sh"]
        S1B["01b-tokenizer-compare.sh"]
        S2["02-temperature.sh"]
        S3["03-context-window.sh"]
        S4["04-reasoning-effort.sh"]
        SMP[("samples/<br/>nginx-error.log<br/>k8s-incident.log")]
        ENV[".env<br/>(fora do Git)"]
    end
    subgraph Docker
        OL["trilha-ollama :11434<br/>llama3.2:1b · qwen3:1.7b"]
        PY["python:3.12-slim<br/>(efêmero, tiktoken)"]
        VOL[("volume<br/>ollama-data")]
    end
    API["api.anthropic.com<br/>/v1/messages<br/>/v1/messages/count_tokens"]

    SMP --> S1 & S2 & S3 & S4
    ENV -.-> S1 & S4
    S1 & S1B & S2 & S3 & S4 -->|"POST /api/generate"| OL
    S1B -->|"docker run --rm"| PY
    OL --- VOL
    S1 & S1B & S2 & S4 -.->|"opcional<br/>ANTHROPIC_API_KEY"| API
```

## Pré-requisitos

- Docker; `bash`, `curl`, `jq`
- ~3 GB de disco para os modelos locais; 8 GB de RAM são suficientes (CPU funciona, GPU acelera)
- Opcional: `ANTHROPIC_API_KEY`. **Custo estimado do lab com a API: menos de US$ 0,20** (`count_tokens` é gratuito; o experimento 4 faz 2 chamadas)

## Execução

```bash
cd 01-fundamentos-prompt-engineering/modulo-1.1-arquitetura-llms/lab-01-token-inspector
cp .env.example .env          # preencha ANTHROPIC_API_KEY se tiver
./scripts/00-setup.sh         # sobe o Ollama e baixa os modelos
./scripts/01-tokens.sh
./scripts/01b-tokenizer-compare.sh
./scripts/02-temperature.sh
./scripts/03-context-window.sh
./scripts/04-reasoning-effort.sh
```

> Se não tiver o plugin `docker compose`, o `00-setup.sh` cai automaticamente para um `docker run` equivalente.

## Experimentos

### 01 — Tokens: capacidade e custo
**Hipótese:** o mesmo conteúdo custa tokens diferentes conforme idioma, formato e tokenizer.
**Como:** Ollama com `raw:true` e `num_predict:1` → `prompt_eval_count` é a contagem de tokens da entrada. Com chave, `POST /v1/messages/count_tokens` (gratuito) dá a contagem real do Claude e projeta o custo mensal de uma triagem automatizada.
**O que observar:** PT > EN em tokens; UUIDs, IPs e timestamps derrubam a razão chars/token; os dois tokenizers discordam.

### 01b — Cada família tem o seu tokenizer
**Hipótese:** o mesmo texto vira quantidades diferentes de tokens, quebrados em pontos diferentes e com IDs diferentes, conforme o tokenizer.
**Como:** um container `python:3.12-slim` descartável roda [`tokenizer_compare.py`](scripts/tokenizer_compare.py), seu primeiro Python, comentado linha a linha com paralelos em Bash. Ele usa a biblioteca `tiktoken` com duas gerações de tokenizer públicas (`cl100k_base`, com 100 mil tokens no vocabulário, e `o200k_base`, com 200 mil) e mostra os pedaços e os IDs. Depois, uma tabela compara as contagens com Llama 3 (Ollama) e Claude (`count_tokens`) para os textos de [`samples/tokenizer-texts.txt`](samples/tokenizer-texts.txt).
**O que observar:** em português, `pagamentos` vira `pag | amentos` no vocabulário menor e 1 token no maior; `payments` tem ID 14507 num tokenizer e 18382 no outro; um UUID custa ~38 tokens em todos. O tokenizer do Claude não é público, então só dá para contá-lo pela API. Por isso, estimar o custo do Claude com `tiktoken` é um erro.

### 02 — Temperature e seed
**Hipótese:** temperatura alta aumenta a variância da resposta; `seed` fixa a torna reprodutível (localmente).
**Como:** mesma classificação de severidade (SEV1/2/3) em `temperature` 0, 0.7 e 1.5, 3x cada; depois 1.5 com `seed:42`. Com chave, tenta `temperature` no Claude e recebe **HTTP 400 (esperado)**.
**O que observar:** em triagem automatizada, variância = alerta classificado diferente a cada execução. E por que os modelos de raciocínio atuais trocaram sampling por `effort`.

### 03 — Janela de contexto e truncamento silencioso
**Hipótese:** quando o prompt excede a janela, o runtime local descarta o **início** sem erro.
**Como:** a causa raiz (`CHG-4471`, `limits.memory=512Mi`) é a primeira linha de um log com ~400 linhas de ruído; pergunta-se por ela com `num_ctx` 2048 e 16384.
**O que observar:** `prompt_eval_count` travado perto de 2048 e a resposta "NAO ENCONTRADO" (ou alucinada) na janela pequena. Confirme com `docker logs trilha-ollama 2>&1 | grep -i trunc`.

### 04 — Modelos de raciocínio: effort × custo
**Hipótese:** mais raciocínio melhora a correlação de eventos, mas custa mais tokens de saída e mais latência.
**Como (com chave):** `claude-opus-5-5`, `thinking: {type: "adaptive", display: "summarized"}` com `output_config.effort` `low` vs `high`, correlacionando os logs do nginx e do Kubernetes. A tabela mostra tokens, custo, tempo e `stop_reason`; as respostas completas ficam em `output/` (ignorado no Git).
**Como (sem chave):** `qwen3:1.7b` com `think:false` vs `think:true`.
**O que observar:** `usage.output_tokens` inclui os tokens de pensamento. A resposta mais cara valeu a diferença?

> O script envia `fallbacks: "default"` com o beta `server-side-fallback-2026-07-01`: se um classificador de segurança recusar o pedido, a API reencaminha a outro modelo em vez de devolver só uma recusa. Ele também verifica `stop_reason == "refusal"` antes de ler o conteúdo. Recusas e guardrails são tema da Fase 5.

## Registro de resultados

Preencha após rodar (isto é evidência de portfólio):

| Experimento | Resultado observado |
|---|---|
| 01 — razão chars/token do `k8s-incident.log` | |
| 01 — custo mensal projetado (10k req) | |
| 01b — tokens da frase PT em cl100k / o200k / llama3 / claude | |
| 02 — temperatura a partir da qual a severidade variou | |
| 03 — `prompt_eval_count` com `num_ctx=2048` / resposta | |
| 04 — out_tok e custo low vs high | |

## Segurança, FinOps & boas práticas deste lab

- Os logs de exemplo são **sintéticos** (IPs de faixas privadas/documentação). Nunca envie logs de produção para uma API externa sem mascarar segredos e PII e sem aval da política de dados.
- A chave fica só no `.env` (no `.gitignore`); os scripts nunca a imprimem.
- `output/` guarda respostas brutas da API e está no `.gitignore`.
- Rode `count_tokens` (gratuito) antes de qualquer processamento em lote, para estimar o custo.

## Limpeza

```bash
docker compose down        # ou: docker rm -f trilha-ollama
docker volume rm lab-01-token-inspector_ollama-data ollama-data 2>/dev/null   # remove os modelos baixados
docker rmi python:3.12-slim                                                    # imagem usada no 01b
```
