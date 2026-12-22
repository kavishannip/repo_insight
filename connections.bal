import ballerina/http;
import ballerinax/ai.genericmodelprovider;

final genericmodelprovider:ModelProvider genericmodelproviderModelprovider = check new ("https://api.openai.com/v1", "gpt-5.6-luna", string `${OPENAI_API_KEY}`, compatibility = {
    extraBody: {
        "reasoning_effort": "none"
    }
});
final http:Client pineconeHttpClient = check new (string `${PINECONE_SERVICE_URL}`);
final McpToolKit GithubMCP = check new ("https://api.githubcopilot.com/mcp/", auth = {
    token: GITHUB_PAT
});
