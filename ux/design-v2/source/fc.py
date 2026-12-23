import socket, json
class FC:
    def __init__(s, port=47800, doc=None):
        s.doc = doc
        s.sock = socket.create_connection(("127.0.0.1", port), timeout=120); s.f = s.sock.makefile("rw"); s.i = 0
    def call(s, method, params):
        s.i += 1
        if s.doc is not None and method in ("engine.execute", "ui.render"):
            params = {**params, "document": s.doc}
        s.f.write(json.dumps({"id": s.i, "method": method, "params": params}) + "\n"); s.f.flush()
        r = json.loads(s.f.readline())
        if not r.get("ok"): raise RuntimeError(json.dumps(r)[:600])
        return r["result"]
    def run(s, cmd, **p): return s.call("engine.execute", {"command": cmd, "params": p})
    def batch(s, cmds): return s.run("command.batch", commands=cmds, label="build")
    def shot(s, path, **p): return s.call("ui.screenshot", {"path": path, **p})
