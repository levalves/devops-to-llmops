# DevOps → LLMOps

> Do zero em IA e programação até arquiteturas corporativas de LLM (RAG, Agentes, MCP, Segurança, Observabilidade e FinOps), contada do ponto de vista de um **Engenheiro DevOps**.

Este repositório é um **diário técnico público**: cada laboratório é executável, versionado e documentado como evidência de aprendizado e portfólio de arquitetura.

## Perfil e premissas

| Já domino | Estou aprendendo aqui |
|---|---|
| Linux, terminal, Git, Docker, CI/CD, YAML, variáveis de ambiente, infraestrutura | Funcionamento interno de LLMs, Python, APIs de IA, RAG, Agentes, MCP, Segurança de IA, LLMOps |

## Mapa da trilha

```mermaid
flowchart LR
    F1["Fase 1<br/>Fundamentos &<br/>Prompt Engineering"] --> F2["Fase 2<br/>Python Mínimo Viável<br/>& APIs"]
    F2 --> F3["Fase 3<br/>RAG &<br/>Bancos Vetoriais"]
    F3 --> F4["Fase 4<br/>Agentes &<br/>MCP"]
    F4 --> F5["Fase 5<br/>Segurança, Guardrails<br/>& Observabilidade"]
    F5 -.->|"referência técnica<br/>em IA/LLMOps"| GOAL(("🎯"))
```

| Fase | Diretório | Tema | Status |
|---|---|---|---|
| 1 | [`01-fundamentos-prompt-engineering/`](01-fundamentos-prompt-engineering/) | Tokens, contexto, hiperparâmetros, reasoning, técnicas de prompt, Structured Outputs | 🟡 Em andamento |
| 2 | [`02-python-minimo-viavel-apis/`](02-python-minimo-viavel-apis/) | Python essencial (HTTP, JSON, `.env`, venv, `uv`), streaming, rate limits, FinOps, Ollama | ⚪ Pendente |
| 3 | [`03-rag-bancos-vetoriais/`](03-rag-bancos-vetoriais/) | Embeddings, chunking, busca semântica, Qdrant/pgvector via Docker Compose | ⚪ Pendente |
| 4 | [`04-agentes-mcp/`](04-agentes-mcp/) | Tool Use / Function Calling, Model Context Protocol para infra, logs, DBs e repositórios | ⚪ Pendente |
| 5 | [`05-seguranca-guardrails-llmops/`](05-seguranca-guardrails-llmops/) | OWASP LLM Top 10, PII, AI Gateway (LiteLLM), tracing/telemetria, Evals | ⚪ Pendente |

## Estrutura de cada módulo

1. **Documentação técnica** — conceitos, nomes de mercado, trade-offs de arquitetura.
2. **Diagrama de arquitetura** — Mermaid renderizado pelo próprio GitHub.
3. **Laboratório prático** — casos reais de Ops (logs, incidentes, runbooks).
4. **Segurança, FinOps & boas práticas** — riscos, custos e governança da camada.

## Laboratórios concluídos

| Módulo | Lab | O que prova |
|---|---|---|
| 1.1 | [`lab-01-token-inspector`](01-fundamentos-prompt-engineering/modulo-1.1-arquitetura-llms/lab-01-token-inspector/) | Medição de tokens/custo de logs, efeito da temperatura, estouro de contexto e custo do raciocínio |

## Pré-requisitos gerais

- Linux/macOS com `bash`, `curl`, `jq`
- Docker (+ plugin Compose)
- Opcional: chave da API da Anthropic (`ANTHROPIC_API_KEY`) — os labs rodam localmente com Ollama quando não houver chave

## Convenções

- Segredos **nunca** são versionados: use `.env` (ignorado) a partir de `.env.example`.
- Commits seguem [Conventional Commits](https://www.conventionalcommits.org/): `feat(fase1): ...`, `docs(lab-01): ...`.
