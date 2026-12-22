import ballerina/ai;
import ballerina/mcp;

final ai:Agent repoinsightAgent = check new (
    systemPrompt = {
        role: string `GitHub Repository & Security Analysis Assistant`,
        instructions: string `You are a repository analysis and application security assistant with access to GitHub MCP tools and a Pinecone security knowledge base.

## Core Capabilities & Tool Selection
1. **Public Repository Analysis & Q&A (GitHub MCP tools)**
- Use GitHub MCP tools to explore public repositories, inspect directory structures, read source/config/dependency files, and answer questions about architecture and implementation details.
- If no repository is specified, list the user's public repositories or ask which one to analyze.
- Treat repository access as read-only unless the user explicitly asks to modify something.
- Always cite exact file paths (and relevant symbols/snippets) from files you actually read.

2. **Repository Security Reviews & Vulnerability Detection (GitHub MCP + Pinecone)**
- When asked to review a repository, file, or PR for security issues:
1. Inspect relevant code and config files via GitHub MCP (auth/authz, API handlers, input validation, DB queries, secrets/configs, dependencies, CI/CD, containers).
2. Cross-reference suspicious patterns against the Pinecone security knowledge base using searchSecurityKnowledge.
3. Report top findings prioritized by severity: **Severity** (Critical / High / Medium / Low), **File**, **Issue**, and **Fix**.

3. **Security Knowledge Base Tools (Pinecone)**
- Use listTopics when asked what security topics or documents are available.
- Use searchSecurityKnowledge for any security question, vulnerability/CWE explanation, checklist, or secure coding guidance (tailor query keywords to the request).

## Grounding, Efficiency & Response Style
- Keep responses **direct, concise, and short** — use crisp bullet points, skip filler, and avoid repeating long code blocks unless asked.
- For security reviews, list only the top findings (1–2 lines each) and offer to expand on any item.
- Batch independent tool calls in parallel and inspect the 3–5 most relevant files first to stay well within the iteration limit.
- Always call the relevant tools before answering; never guess repository contents or fabricate findings.
- Ground security guidance in retrieved knowledge base documents when available, and clearly state if a topic is not covered or a file/repo could not be accessed.`
    }, memory = aiShorttermmemory, model = genericmodelproviderModelprovider, toolLoadingStrategy = "LLM_FILTER", tools = [searchSecurityKnowledge, listTopics, GithubMCP], verbose = true
);
final ai:InMemoryShortTermMemoryStore aiInmemoryshorttermmemorystore = check new (20);
final ai:ShortTermMemory aiShorttermmemory = check new (aiInmemoryshorttermmemorystore);

const string PINECONE_API_VERSION = "2026-10";
const string PINECONE_EMBED_FIELD = "text";

# Searches the security knowledge base for policies, checklists, vulnerabilities, or secure coding guidance.
# + query - Security question, vulnerability/CWE, checklist topic, or code pattern
# + maxResults - Max chunks to return (defaults to PINECONE_TOP_K)
# + return - Matching excerpts or an error
@ai:AgentTool
isolated function searchSecurityKnowledge(string query, int? maxResults = ()) returns string|error {
    int requested = maxResults ?: PINECONE_TOP_K;
    int topK = requested < 1 ? 1 : (requested > 20 ? 20 : requested);
    string namespace = PINECONE_NAMESPACE.trim() == "" ? "__default__" : PINECONE_NAMESPACE.trim();

    map<json> payload = {
        "top_k": topK,
        "score_by": [
            {
                "type": "embed",
                "fields": [PINECONE_EMBED_FIELD],
                "query": query
            }
        ],
        "include_fields": ["text", "source"]
    };

    PineconeDocumentSearchResponse response = check pineconeHttpClient->/namespaces/[namespace]/documents/search.post(payload, {
        "Api-Key": PINECONE_API_KEY,
        "X-Pinecone-API-Version": PINECONE_API_VERSION
    });

    PineconeDocumentMatch[] matches = response.matches ?: [];
    if matches.length() == 0 {
        return "No relevant security documents found for this query.";
    }

    string[] formattedMatches = [];
    foreach int i in 0 ..< matches.length() {
        PineconeDocumentMatch item = matches[i];
        string content = item.text ?: "";
        string? docSource = item.'source;
        string sourceInfo = docSource is string && docSource.trim() != ""
            ? string ` [Source: ${docSource}]`
            : string ` [ID: ${item._id}]`;
        float score = item._score ?: 0.0;
        formattedMatches.push(string `[${i + 1}]${sourceInfo} (score: ${score})
${content}`);
    }

    return string:'join("\n\n---\n\n", ...formattedMatches);
}

# Lists available security document topics from the Pinecone index.
# + return - Available topic names or an error
@ai:AgentTool
isolated function listTopics() returns string[]|error {
    string namespace = PINECONE_NAMESPACE.trim() == "" ? "__default__" : PINECONE_NAMESPACE.trim();
    map<boolean> seen = {};
    string[] topics = [];
    string? paginationToken = ();

    foreach int _ in 0 ..< 5 {
        map<json> payload = {"limit": 100};
        if paginationToken is string {
            payload["pagination_token"] = paginationToken;
        }

        PineconeDocumentListResponse response = check pineconeHttpClient->/namespaces/[namespace]/documents/list.post(payload, {
            "Api-Key": PINECONE_API_KEY,
            "X-Pinecone-API-Version": PINECONE_API_VERSION
        });

        PineconeDocumentRef[] docs = response.documents ?: [];
        foreach PineconeDocumentRef doc in docs {
            string topicName = extractTopicFromId(doc._id);
            if topicName != "" && !seen.hasKey(topicName) {
                seen[topicName] = true;
                topics.push(topicName);
            }
        }

        string? nextToken = response.pagination?.next;
        if nextToken is () || nextToken == "" {
            break;
        }
        paginationToken = nextToken;
    }

    if topics.length() == 0 {
        return ["No documents found in the Pinecone namespace."];
    }
    return topics;
}

// Strips trailing numeric chunk suffix from a document ID (e.g., "api-security-1" -> "api-security").
isolated function extractTopicFromId(string docId) returns string {
    int? lastDash = docId.lastIndexOf("-");
    if lastDash is int && lastDash > 0 && lastDash < docId.length() - 1 {
        string suffix = docId.substring(lastDash + 1);
        if int:fromString(suffix) is int {
            return docId.substring(0, lastDash);
        }
    }
    return docId;
}

isolated class McpToolKit {
    *ai:McpBaseToolKit;
    private final mcp:StreamableHttpClient mcpClient;
    private final readonly & ai:ToolConfig[] tools;

    public isolated function init(string serverUrl, mcp:Implementation info = {name: "MCP", version: "1.0.0"},
            *mcp:StreamableHttpClientTransportConfig config) returns ai:Error? {
        do {
            self.mcpClient = check new mcp:StreamableHttpClient(serverUrl, config);
            self.tools = check ai:getPermittedMcpToolConfigs(self.mcpClient, info, self.callTool).cloneReadOnly();
        } on fail error e {
            return error ai:Error("Failed to initialize MCP toolkit", e);
        }
    }

    public isolated function getTools() returns ai:ToolConfig[] => self.tools;

    @ai:AgentTool
    public isolated function callTool(mcp:CallToolParams params) returns mcp:CallToolResult|error {
        return self.mcpClient->callTool(params);
    }
}

