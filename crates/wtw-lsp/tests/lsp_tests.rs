use serde_json::json;
use wtw_lsp::LspServer;

#[test]
fn lsp_initialize_diagnostics_code_action_and_shutdown() {
    let mut server = LspServer::new(vec!["general".into(), "tech-docs".into()]).unwrap();

    let init = server.handle_message(&json!({
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {}
    }));
    assert_eq!(init.len(), 1);
    assert_eq!(init[0]["result"]["capabilities"]["codeActionProvider"], true);

    let open = server.handle_message(&json!({
        "jsonrpc": "2.0",
        "method": "textDocument/didOpen",
        "params": {
            "textDocument": {
                "uri": "file:///test.md",
                "text": "We has a simple doc that simply works."
            }
        }
    }));
    assert_eq!(open[0]["method"], "textDocument/publishDiagnostics");
    let diags = open[0]["params"]["diagnostics"].as_array().unwrap();
    assert!(diags.iter().any(|d| d["code"] == "GRM-0142"));
    assert!(diags.iter().any(|d| d["code"] == "TD001"));

    let actions = server.handle_message(&json!({
        "jsonrpc": "2.0",
        "id": 2,
        "method": "textDocument/codeAction",
        "params": { "textDocument": { "uri": "file:///test.md" } }
    }));
    let list = actions[0]["result"].as_array().unwrap();
    assert!(!list.is_empty());
    assert!(list.iter().any(|a| a["kind"] == "quickfix"));

    let shutdown = server.handle_message(&json!({
        "jsonrpc": "2.0",
        "id": 3,
        "method": "shutdown"
    }));
    assert_eq!(shutdown.len(), 1);
    assert!(server.should_exit());
}
