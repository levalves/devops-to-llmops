# Módulo 1.1 — Arquitetura Interna de LLMs

> Tokens, Janela de Contexto, Hiperparâmetros e Modelos de Raciocínio — vistos como um engenheiro de infraestrutura vê um serviço: **unidade de medida, capacidade, configuração e custo.**

---

## 1. Documentação Técnica

### 1.1 O que um LLM realmente faz

Um LLM (Large Language Model) é uma função **stateless** que recebe uma sequência de tokens e devolve uma **distribuição de probabilidade** sobre qual deve ser o próximo token. Só isso. Todo o "texto gerado" é esse passo repetido em loop:

```
entrada (tokens) → [modelo Transformer] → probabilidades do próximo token → amostragem → token escolhido
                                       ↑______________ anexa e repete ______________|
```

Paralelos de Ops:

| Conceito de LLM | Analogia DevOps |
|---|---|
| Modelo (pesos) | Imagem Docker imutável — mesmo artefato, comportamento depende da entrada e da config |
| Inferência | Execução de um container efêmero: sem estado entre chamadas |
| "Memória" de conversa | **Não existe no servidor.** O cliente reenvia o histórico inteiro a cada request (como um `curl` que manda o payload completo toda vez) |
| Geração autoregressiva | Um `while` que roda até `stop_reason` ou `max_tokens` |

Nomes de mercado: **Transformer** (arquitetura, paper *"Attention Is All You Need"*, 2017), **decoder-only** (GPT, Claude, Llama), **inferência autoregressiva**, **pré-treino + post-training** (RLHF/RLAIF, que transforma um "completador de texto" em um assistente).

### 1.2 Tokens — a unidade de medida (e de cobrança)

O modelo não lê caracteres nem palavras: lê **tokens**, pedaços de texto definidos por um **tokenizer** (algoritmos tipo BPE — *Byte Pair Encoding*). Cada modelo/família tem o seu.

- Inglês comum: ~4 caracteres por token. Português, código, JSON, UUIDs, hashes, IPs e stack traces **gastam mais tokens por caractere**.
- Tokens são a métrica de **capacidade** (cabem na janela?), **latência** (mais tokens de saída = mais tempo) e **custo** (cobrança por milhão de tokens, separada entre entrada e saída).
- **Tokenizers não são intercambiáveis.** Usar `tiktoken` (OpenAI) para estimar tokens do Claude erra em 15–20% ou mais. Meça com o endpoint do próprio provedor (`/v1/messages/count_tokens` na Anthropic; `prompt_eval_count` no Ollama).

> **Regra de Ops:** log bruto é o pior caso de tokenização. Timestamps ISO, request IDs e hashes viram dezenas de tokens cada. Filtrar/agrupar antes de enviar ao LLM é a primeira otimização de FinOps.

### 1.3 Janela de contexto — a "RAM" do modelo

A **context window** é o número máximo de tokens que cabem em **uma** requisição: `system prompt + histórico + documentos + ferramentas + resposta gerada`.

| Aspecto | Detalhe |
|---|---|
| Tamanho | Varia de ~4K (modelos locais pequenos com config padrão) a 1M tokens (modelos de fronteira atuais) |
| Limite duro | Estourou → erro 400 (APIs) ou **truncamento silencioso** (muitos runtimes locais, ex: Ollama com `num_ctx` baixo descarta o início do prompt) |
| Custo | Você paga por **todo** token de entrada, em **todo** request. Conversa de 20 turnos = histórico reenviado 20 vezes |
| Qualidade | Mais contexto ≠ melhor resposta. Informação no meio de contextos longos tende a ser menos "lembrada" (*lost in the middle*); ruído degrada a precisão (*context rot*) |
| Saída | `max_tokens` é um teto separado para a resposta; atingir o teto corta a resposta no meio (`stop_reason: max_tokens`) |

Técnicas de gestão de contexto que veremos na trilha: **prompt caching** (reaproveitar prefixo estável — reduz custo e latência), **compaction** (resumir histórico antigo), **RAG** (Fase 3: buscar só os trechos relevantes em vez de colar tudo).

### 1.4 Hiperparâmetros de inferência (sampling)

São a "configuração de runtime" da geração — controlam **como** o próximo token é escolhido a partir da distribuição de probabilidades:

| Parâmetro | O que faz | Analogia | Uso típico em Ops |
|---|---|---|---|
| `temperature` | Achata (alto) ou aguça (baixo) a distribuição. `0` ≈ sempre o token mais provável | "Nível de aleatoriedade" do scheduler | Baixa (0–0.3) para triagem/classificação; alta para brainstorm |
| `top_p` (nucleus) | Só sorteia entre os tokens cuja probabilidade acumulada soma `p` | Filtro de percentil | Raramente ajustado junto com temperature |
| `top_k` | Só sorteia entre os `k` tokens mais prováveis | `head -n k` | Modelos locais |
| `seed` | Fixa o gerador aleatório | `RANDOM=42` | Reprodutibilidade em testes (local) |
| `max_tokens` / `num_predict` | Teto de tokens gerados | `timeout`/`ulimit` | **Controle de custo** e de latência |
| `stop` sequences | Para ao encontrar uma string | `grep -m1` | Delimitar saídas |
| `num_ctx` (Ollama) | Tamanho da janela de contexto alocada | Tamanho de buffer/RAM | Aumentar consome mais VRAM/RAM |

**Trade-off importante (2026):** nos modelos de raciocínio de fronteira, os provedores estão **removendo** os parâmetros de sampling. Na API atual da Anthropic, enviar `temperature`, `top_p` ou `top_k` retorna **HTTP 400** nos modelos atuais; o controle passou a ser feito por **`effort`** (quanto o modelo pensa) e pelo próprio prompt. Determinismo nesses modelos vem de **prompt bem especificado + Structured Outputs (Módulo 1.3) + evals (Fase 5)**, não de `temperature: 0`. Em modelos locais/abertos (Ollama, vLLM) os parâmetros clássicos continuam valendo — por isso o lab usa os dois mundos.

> Nem com `temperature: 0` há garantia de determinismo bit-a-bit em GPU (batching, ponto flutuante). Trate LLM como componente **não determinístico** e projete validação na saída.

### 1.5 Modelos de raciocínio (reasoning models)

Modelos de raciocínio geram uma etapa de **pensamento interno** (*thinking*, *chain of thought* treinado via RL) antes da resposta final. Nomes de mercado: *extended thinking*, *adaptive thinking*, *test-time compute*, *reasoning tokens*.

| Aspecto | Modelo "direto" | Modelo de raciocínio |
|---|---|---|
| Qualidade em tarefas multi-etapa (RCA, correlação de eventos, planejamento) | Menor | Muito maior |
| Latência | Baixa | Maior (segundos a minutos) |
| Custo | Só tokens de resposta | **Tokens de pensamento são cobrados como tokens de saída**, mesmo quando não exibidos |
| Controle | `temperature` etc. | `effort` (`low` → `max`) e prompt |
| Visibilidade | — | Raciocínio bruto não é exposto; pode vir um **resumo** (`display: "summarized"`) ou vazio (`"omitted"`) |

Na API da Anthropic (modelos atuais, ex. `claude-opus-5-5`):
- O raciocínio é **adaptativo**: o modelo decide quanto pensar; você regula com `output_config.effort` (`low`, `medium` — padrão neste modelo —, `high`, `xhigh`, `max`).
- O antigo `budget_tokens` (orçamento fixo de pensamento) foi substituído pelo `effort` e é rejeitado com 400 nos modelos atuais.
- `usage.output_tokens` na resposta **inclui** os tokens de pensamento → é aí que o FinOps enxerga o custo do raciocínio.

Modelos locais equivalentes: **Qwen3**, **DeepSeek-R1** (no Ollama, `"think": true` separa o pensamento da resposta).

**Quando usar reasoning em Ops:** análise de causa raiz, correlação de múltiplos logs, revisão de mudanças de infra, planejamento de runbooks. **Quando não usar:** classificação simples de alertas em alto volume, extração de campos, roteamento — use `effort: low` ou um modelo menor/mais barato.

### 1.6 Trade-offs de arquitetura (resumo para decisão)

| Decisão | Opção A | Opção B | Critério |
|---|---|---|---|
| Hospedagem | API gerenciada (Anthropic, Bedrock, Vertex) | Local/self-hosted (Ollama, vLLM) | Qualidade e janela vs. soberania de dados, custo fixo de GPU, latência de rede |
| Tamanho do modelo | Fronteira (Opus/Fable) | Pequeno (Haiku, 1–8B local) | Complexidade da tarefa × volume × custo |
| Contexto | Colar tudo (janela grande) | Selecionar (filtro, RAG) | Custo por request e qualidade |
| Raciocínio | `effort` alto | `effort` baixo | Custo por **tarefa concluída**, não por request |

---

## 2. Diagrama de Arquitetura

### 2.1 Ciclo de vida de uma requisição

```mermaid
flowchart LR
    subgraph Cliente["Cliente (script/app)"]
        A["System prompt<br/>+ histórico<br/>+ log/documento<br/>+ pergunta"]
    end

    subgraph Provedor["Provedor de inferência (API ou Ollama)"]
        T["Tokenizer<br/>(texto → IDs)"]
        W{"Cabe na janela<br/>de contexto?"}
        M["Transformer<br/>(atenção sobre<br/>todos os tokens)"]
        R["Raciocínio<br/>(thinking tokens)<br/>controlado por effort"]
        S["Sampling<br/>temperature / top_p / top_k<br/>(modelos locais)"]
        L{"stop_reason?<br/>end_turn / max_tokens"}
        D["Detokenizer<br/>(IDs → texto)"]
    end

    A -->|"HTTP POST JSON"| T --> W
    W -->|"não"| E["400 ou truncamento<br/>silencioso"]
    W -->|"sim"| M --> R --> S --> L
    L -->|"continua"| M
    L -->|"fim"| D -->|"texto + usage<br/>(input/output tokens)"| U["Billing / FinOps"]
    D --> A
```

### 2.2 Composição da janela de contexto

```mermaid
flowchart TB
    subgraph CW["Janela de contexto (ex: 1M tokens) — tudo é cobrado como entrada"]
        direction TB
        SP["System prompt<br/>(estável → candidato a cache)"]
        TD["Definições de ferramentas"]
        HI["Histórico da conversa<br/>(cresce a cada turno)"]
        DOC["Documentos / logs / chunks RAG"]
        Q["Pergunta atual"]
    end
    subgraph OUT["Saída — cobrada como output (mais cara)"]
        TH["Thinking tokens"]
        RESP["Resposta (até max_tokens)"]
    end
    CW --> OUT
```

---

## 3. Laboratório Prático

➡️ **[`lab-01-token-inspector/`](lab-01-token-inspector/)** — medir tokens e custo de logs reais, observar o efeito da temperatura numa triagem de incidente, provocar estouro de janela de contexto e comparar o custo de `effort` baixo vs. alto numa análise de causa raiz.

---

## 4. Segurança, FinOps & Boas Práticas

### Segurança
- **Logs contêm segredos e PII** (tokens em URLs, e-mails, IPs, headers `Authorization`). Enviar log para uma API externa é **transferência de dados para terceiro**: verifique a política de dados da empresa e mascare antes (Fase 5 automatiza isso).
- **Truncamento silencioso é um risco operacional:** se o início do contexto (onde normalmente fica o system prompt com as regras) for descartado, o modelo perde as instruções de segurança. Monitore `prompt_eval_count`/`input_tokens` vs. limite.
- **Chaves de API** em `.env` (no `.gitignore`), nunca em scripts, nunca em `docker-compose.yml`. Em CI use secrets do pipeline.
- **Não determinismo:** nunca execute ações automatizadas a partir de texto livre do modelo sem validação (Structured Outputs + checagens).

### FinOps
- **Custo por request = `input_tokens × preço_in + output_tokens × preço_out`.** Saída custa ~5× a entrada; tokens de pensamento contam como saída.
- Referência de preço (USD por 1M tokens, nov/2026): `claude-opus-5-5` $4 in / $20 out; `claude-sonnet-5-5` $2 / $10; `claude-haiku-5-5` $0.10 / $0.50. Confirme sempre na página de preços do provedor.
- Alavancas em ordem: (1) **reduzir entrada** (filtrar logs, dedupe), (2) **prompt caching** do prefixo estável, (3) **limitar saída** (`max_tokens`, pedir respostas concisas), (4) **ajustar `effort`** por rota, (5) **modelo menor** onde a qualidade se mantiver, (6) **Batch API** (50% off) para tarefas assíncronas.
- Meça **custo por tarefa concluída**: um request barato que precisa de 3 retries não é barato.
- Use `count_tokens` (gratuito) para estimar antes de rodar em lote.

### Governança
- Registre em todo request: modelo, `input_tokens`, `output_tokens`, `stop_reason`, latência → base do dashboard de LLMOps (Fase 5).
- Defina por caso de uso: modelo permitido, `effort`, `max_tokens` e orçamento mensal — como você faria com *requests/limits* no Kubernetes.
