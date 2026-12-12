import Foundation

public enum DecisionCode: String, CaseIterable, Sendable {
    case curl
    case python = "Python"
    case typescript = "TypeScript"

    @concurrent
    public func render(_ request: DecisionRequest, config: ServerConfig) async throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        let body = String(decoding: try encoder.encode(request), as: UTF8.self)
        let url = config.decisionsURL.absoluteString
        let authenticated = config.requiresNetworkSecret
        switch self {
        case .curl:
            let auth = authenticated ? #" -H "Authorization: Bearer $VERDICT_TOKEN""# : ""
            return """
            curl -fsS '\(url)' -H 'Content-Type: application/json'\(auth) --data-binary @- <<'VERDICT_JSON'
            \(body)
            VERDICT_JSON

            """
        case .python:
            let auth = authenticated ? #", "Authorization": "Bearer " + os.environ["VERDICT_TOKEN"]"# : ""
            let literal = String(decoding: try encoder.encode(body), as: UTF8.self)
            return """
            import os, urllib.request
            headers = {"Content-Type": "application/json"\(auth)}
            body = \(literal).encode("utf-8")
            request = urllib.request.Request("\(url)", data=body, headers=headers)
            with urllib.request.urlopen(request, timeout=600) as response:
                print(response.read().decode("utf-8"))
            """
        case .typescript:
            let auth = authenticated ? #", "Authorization": "Bearer " + process.env.VERDICT_TOKEN"# : ""
            let literal = String(decoding: try encoder.encode(body), as: UTF8.self)
            return """
            async function decide() {
              const response = await fetch("\(url)", {
                method: "POST",
                redirect: "error",
                headers: { "Content-Type": "application/json"\(auth) },
                body: \(literal),
              })
              if (!response.ok) throw new Error(await response.text())
              console.log(await response.json())
            }
            decide()
            """
        }
    }
}
