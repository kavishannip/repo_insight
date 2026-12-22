import ballerina/ai;
import ballerina/http;

listener http:Listener repoInsightListener = new (8090);

service / on repoInsightListener {
    resource function get health() returns record {|string status;|} {
        return {status: "ok"};
    }

    resource function post chat(@http:Payload ai:ChatReqMessage request) returns ai:ChatRespMessage|error {
        string reply = check repoinsightAgent.run(request.message, request.sessionId);
        return {message: reply};
    }
}
