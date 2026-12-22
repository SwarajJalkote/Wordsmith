const vscode = require("vscode");
const { spawn } = require("child_process");

let serverProcess = null;
let diagnosticsCollection = null;

function encodeLspMessage(obj) {
  const body = Buffer.from(JSON.stringify(obj), "utf8");
  return Buffer.concat([Buffer.from(`Content-Length: ${body.length}\r\n\r\n`, "utf8"), body]);
}

function send(msg) {
  if (serverProcess && serverProcess.stdin.writable) {
    serverProcess.stdin.write(encodeLspMessage(msg));
  }
}

function activate(context) {
  const config = vscode.workspace.getConfiguration("wordsmith");
  const serverPath = config.get("serverPath", "wtw-lsp");
  diagnosticsCollection = vscode.languages.createDiagnosticCollection("wordsmith");
  context.subscriptions.push(diagnosticsCollection);

  serverProcess = spawn(serverPath, [], { stdio: ["pipe", "pipe", "pipe"] });
  let buffer = Buffer.alloc(0);

  serverProcess.stdout.on("data", (chunk) => {
    buffer = Buffer.concat([buffer, chunk]);
    while (true) {
      const headerEnd = buffer.indexOf("\r\n\r\n");
      if (headerEnd === -1) break;
      const header = buffer.slice(0, headerEnd).toString("utf8");
      const match = /Content-Length:\s*(\d+)/i.exec(header);
      if (!match) break;
      const length = parseInt(match[1], 10);
      const total = headerEnd + 4 + length;
      if (buffer.length < total) break;
      const msg = JSON.parse(buffer.slice(headerEnd + 4, total).toString("utf8"));
      buffer = buffer.slice(total);

      if (msg.method === "textDocument/publishDiagnostics" && msg.params) {
        const uri = vscode.Uri.parse(msg.params.uri);
        const mapped = (msg.params.diagnostics || []).map((d) => {
          const range = new vscode.Range(
            d.range.start.line,
            d.range.start.character,
            d.range.end.line,
            d.range.end.character
          );
          const sev = d.severity === 1 ? vscode.DiagnosticSeverity.Error : d.severity === 2 ? vscode.DiagnosticSeverity.Warning : vscode.DiagnosticSeverity.Information;
          const diag = new vscode.Diagnostic(range, d.message, sev);
          diag.source = "wordsmith";
          diag.code = d.code;
          return diag;
        });
        diagnosticsCollection.set(uri, mapped);
      }
    }
  });

  send({ jsonrpc: "2.0", id: 1, method: "initialize", params: {} });

  context.subscriptions.push(
    vscode.workspace.onDidOpenTextDocument((doc) => {
      send({
        jsonrpc: "2.0",
        method: "textDocument/didOpen",
        params: { textDocument: { uri: doc.uri.toString(), text: doc.getText() } },
      });
    }),
    vscode.workspace.onDidChangeTextDocument((event) => {
      send({
        jsonrpc: "2.0",
        method: "textDocument/didChange",
        params: {
          textDocument: { uri: event.document.uri.toString() },
          contentChanges: [{ text: event.document.getText() }],
        },
      });
    }),
    vscode.workspace.onDidCloseTextDocument((doc) => {
      send({
        jsonrpc: "2.0",
        method: "textDocument/didClose",
        params: { textDocument: { uri: doc.uri.toString() } },
      });
    })
  );
}

function deactivate() {
  if (serverProcess) {
    send({ jsonrpc: "2.0", id: 99, method: "shutdown" });
    send({ jsonrpc: "2.0", method: "exit" });
    serverProcess.kill();
    serverProcess = null;
  }
}

module.exports = { activate, deactivate };
