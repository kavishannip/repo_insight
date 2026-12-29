# Repo Insight — AI Chat Agent (WSO2 Integrator / Ballerina)

An AI chat agent built with **WSO2 Integrator: BI** (**Ballerina `2201.14.2`**) that analyzes public GitHub repositories and cross-checks code and configurations against a **Pinecone** security knowledge base using **GitHub MCP** tools and **OpenAI**.

---

## Video Tutorial

[![Build an AI Chat Agent with WSO2 (Choreo) Integrator](./assets/thumbnail.jpg)](https://youtu.be/5cqRxkZdI8k)

- **Watch the walkthrough:** [Build an AI Chat Agent with WSO2 (Choreo) Integrator](https://youtu.be/5cqRxkZdI8k)
- **Full playlist:** [YouTube Playlist](https://youtube.com/playlist?list=PLOOCJLyStvXs&si=x8hrlZrEIOp8lFZF)

---

## Features

- **Public GitHub Repository Analysis (GitHub MCP):** Connects to the official GitHub MCP server (`https://api.githubcopilot.com/mcp/`) via `ballerina/mcp` to explore directory structures, read source/config/dependency files, inspect issues, and answer architecture questions.
- **Security Knowledge Base (Pinecone):** Uses Pinecone's integrated-embedding document search API (`X-Pinecone-API-Version: 2026-10`) to run semantic similarity searches over security guidelines and list available security topics.
- **Security Reviews:** Cross-references suspicious repository patterns against retrieved security guidelines and reports prioritized findings (**Critical / High / Medium / Low**) with file paths, issues, and fixes.
- **Conversation Memory & Tool Filtering:** Uses in-memory short-term memory (`20` messages) and `LLM_FILTER` tool loading strategy to keep tool selection focused.
- **Choreo Cloud Ready:** Includes an `ai:Listener` HTTP chat service on port `8090` and a `.choreo/component.yaml` (`schemaVersion: 1.2`) descriptor with pre-defined `configForm` fields.

---

## Architecture

```mermaid
flowchart LR
    Client["Client / Choreo Gateway"] -->|POST /chat :8090| Listener["ai:Listener (main.bal)"]
    Listener --> Agent["repoinsightAgent (agents.bal)"]
    Agent --> Memory["InMemoryShortTermMemoryStore (20)"]
    Agent --> LLM["OpenAI API (gpt-5.6-luna)"]
    Agent --> MCP["GithubMCP (api.githubcopilot.com/mcp/)"]
    Agent --> Search["searchSecurityKnowledge"]
    Agent --> Topics["listTopics"]
    Search --> Pinecone["Pinecone Index (pineconeHttpClient)"]
    Topics --> Pinecone
```

### Agent Configuration (`agents.bal` & `connections.bal`)

| Setting | Value |
|---|---|
| Package | `kavishannipun/repo_insight:0.1.0` (`Ballerina 2201.14.2`) |
| Model Provider | `ballerinax/ai.genericmodelprovider` (`https://api.openai.com/v1`, model `gpt-5.6-luna`, `reasoning_effort: "none"`) |
| Memory | `ai:ShortTermMemory` backed by `ai:InMemoryShortTermMemoryStore(20)` |
| Tool Loading Strategy | `LLM_FILTER` |
| Verbose Logging | `true` |
| Service Listener | `ai:Listener` on port `8090` (`POST /chat`) |

### Agent Tools

| Tool | Source | Description |
|---|---|---|
| `searchSecurityKnowledge(string query, int? maxResults = ())` | `agents.bal` | Runs semantic search against `/namespaces/[namespace]/documents/search` on Pinecone (`top_k` defaults to `PINECONE_TOP_K`, clamped to `1–20`; blank namespace defaults to `__default__`). Returns matching excerpts with source/ID and similarity score. |
| `listTopics()` | `agents.bal` | Paginates `/namespaces/[namespace]/documents/list` (up to 5 pages × 100 docs), strips trailing numeric chunk suffixes (e.g., `api-security-1` → `api-security`), and returns deduplicated topic names. |
| `GithubMCP` | `connections.bal` / `agents.bal` | `McpToolKit` wrapping `mcp:StreamableHttpClient` for `https://api.githubcopilot.com/mcp/` with Bearer token auth (`GITHUB_PAT`). |

---

## Project Structure

```text
.
├── .choreo/
│   └── component.yaml   # Choreo schemaVersion 1.2 endpoint & configForm definitions
├── .gitignore           # Ignores Config.toml, .env, .env.*, target/, _agent_chat.bal
├── Ballerina.toml       # Package manifest (kavishannipun/repo_insight:0.1.0)
├── Dependencies.toml    # Locked Ballerina dependencies
├── agents.bal           # repoinsightAgent, memory store, Pinecone tools, McpToolKit
├── config.bal           # Configurable variable declarations
├── connections.bal      # OpenAI model provider, Pinecone HTTP client, GithubMCP
├── main.bal             # Production ai:Listener service on port 8090 (POST /chat)
├── types.bal            # Pinecone API response record types
└── assets/
    └── thumbnail.jpg    # Video tutorial thumbnail
```

---

## Prerequisites

- [Ballerina](https://ballerina.io/) `2201.14.2` (Swan Lake Update 14) or [WSO2 Integrator: BI](https://wso2.com/integrator/bi/) VS Code extension
- An **OpenAI API key** (with access to `gpt-5.6-luna`, or update the model name in `connections.bal`)
- A **Pinecone** index with integrated text embeddings (field `text`, e.g., `llama-text-embed-v2`) and an API key
- A **GitHub Fine-Grained Personal Access Token** (read-only access to public repositories is sufficient)

---

## Configuration

All runtime settings are declared as Ballerina `configurable` variables in `config.bal`:

| Variable (`Config.toml`) | Environment Variable (`BAL_CONFIG_VAR_*`) | Type | Description |
|---|---|---|---|
| `OPENAI_API_KEY` | `BAL_CONFIG_VAR_OPENAI_API_KEY` | `string` (secret) | OpenAI API key |
| `PINECONE_SERVICE_URL` | `BAL_CONFIG_VAR_PINECONE_SERVICE_URL` | `string` | Pinecone index host URL (e.g. `https://<index>.svc.<env>.pinecone.io`) |
| `PINECONE_TOP_K` | `BAL_CONFIG_VAR_PINECONE_TOP_K` | `int` | Default number of chunks returned by `searchSecurityKnowledge` (e.g. `5`) |
| `PINECONE_NAMESPACE` | `BAL_CONFIG_VAR_PINECONE_NAMESPACE` | `string` | Pinecone namespace (e.g. `__default__`) |
| `PINECONE_API_KEY` | `BAL_CONFIG_VAR_PINECONE_API_KEY` | `string` (secret) | Pinecone API key |
| `GITHUB_PAT` | `BAL_CONFIG_VAR_GITHUB_PAT` | `string` (secret) | GitHub Personal Access Token for GitHub MCP |

### Local Setup (`Config.toml`)

Create a `Config.toml` file in the repository root (already listed in `.gitignore` — **never commit it**):

```toml
[kavishannipun.repo_insight]
OPENAI_API_KEY = "<your-openai-api-key>"
PINECONE_SERVICE_URL = "https://<your-pinecone-index-host>"
PINECONE_TOP_K = 5
PINECONE_NAMESPACE = "__default__"
PINECONE_API_KEY = "<your-pinecone-api-key>"
GITHUB_PAT = "<your-github-pat>"
```

---

## Running Locally

```bash
bal run
```

The chat service starts on `http://localhost:8090`.

### Test with `curl`

```bash
curl -X POST http://localhost:8090/chat \
  -H "Content-Type: application/json" \
  -d '{
    "message": "List the available security knowledge topics",
    "sessionId": "session-1"
  }'
```

**Example prompts to try:**
- `"List the available security knowledge topics"`
- `"List my public repositories"`
- `"Give me a short summary of the wso2/product-apim repository"`
- `"Review authentication in <owner>/<repo> against our security guidelines"`

---

## Deploying to Choreo Cloud

This repository includes `.choreo/component.yaml` (`schemaVersion: 1.2`), which automatically:
1. Exposes the `repo-insight-chat` REST endpoint on port `8090` (`basePath: /`, `Public` visibility).
2. Generates labeled configuration form inputs in **Configure & Deploy** for all 6 `BAL_CONFIG_VAR_*` environment variables (with API keys and PAT marked as `secret`).

> **Why `BAL_CONFIG_VAR_`?** Ballerina binds OS environment variables to `configurable` declarations only when prefixed with `BAL_CONFIG_VAR_`.

### Calling the Deployed Endpoint

After deploying and generating an API key on Choreo's **Credentials / Security** page:

```bash
curl -X POST "<your-choreo-invoke-url>/chat" \
  -H "Content-Type: application/json" \
  -H "x-api-key: <your-choreo-api-key>" \
  -d '{
    "message": "List my public repos",
    "sessionId": "session-1"
  }'
```
