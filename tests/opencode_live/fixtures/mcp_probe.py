import sys, json
# gate-logic fixture (§11.4.289(C)): a minimal stdio MCP server so OC-02 can be driven against the REAL opencode binary; never evidence about any real MCP server
def send(o): sys.stdout.write(json.dumps(o)+"\n"); sys.stdout.flush()
for line in sys.stdin:
    try: m=json.loads(line)
    except Exception: continue
    mid=m.get("id"); meth=m.get("method")
    if mid is None: continue
    if meth=="initialize":
        send({"jsonrpc":"2.0","id":mid,"result":{"protocolVersion":m.get("params",{}).get("protocolVersion","2025-06-18"),"capabilities":{"tools":{}},"serverInfo":{"name":"probe","version":"0.0.1"}}})
    elif meth=="tools/list": send({"jsonrpc":"2.0","id":mid,"result":{"tools":[{"name":"ping","description":"p","inputSchema":{"type":"object","properties":{}}}]}})
    elif meth in ("prompts/list",): send({"jsonrpc":"2.0","id":mid,"result":{"prompts":[]}})
    elif meth in ("resources/list",): send({"jsonrpc":"2.0","id":mid,"result":{"resources":[]}})
    elif meth in ("resources/templates/list",): send({"jsonrpc":"2.0","id":mid,"result":{"resourceTemplates":[]}})
    else: send({"jsonrpc":"2.0","id":mid,"error":{"code":-32601,"message":"nf"}})
