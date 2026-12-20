#!/usr/bin/env python3
"""Banco de pruebas de la fase 0: arranca sQLux sin pantalla por su puente MCP.
uso: qrun.py INI [--wait S] [--shot f.png] [--keys TEXT] [--mem ADDR:LEN]
Cada ejecucion arranca y para su propio emulador (nunca toca el de la sesion).
"""
import argparse, base64, json, os, subprocess, sys, time
MCP = os.path.expanduser("~/src/sQLux-mcp/tools/sqlux-mcp.py")
SQLUX = os.path.expanduser("~/src/sQLux-mcp/build/sqlux")
HERE = os.path.dirname(os.path.abspath(__file__))

class Q:
    def __init__(self, ini):
        env = dict(os.environ, SDL_VIDEODRIVER="dummy", SDL_AUDIODRIVER="dummy")
        self.p = subprocess.Popen(["python3", MCP, "--cwd", HERE, SQLUX, "-f", ini],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=env)
        self.n = 0
        self.rpc("initialize", {"protocolVersion": "2025-06-18"})
    def rpc(self, m, params):
        self.n += 1
        self.p.stdin.write((json.dumps({"jsonrpc": "2.0", "id": self.n, "method": m, "params": params}) + "\n").encode())
        self.p.stdin.flush()
        return json.loads(self.p.stdout.readline())["result"]
    def call(self, name, **a): return self.rpc("tools/call", {"name": name, "arguments": a})
    def tools(self): return self.rpc("tools/list", {})
    def mem(self, a, n): return base64.b64decode(self.call("read_memory", address=a, length=n)["structuredContent"]["data"])
    def shot(self, path): open(path, "wb").write(base64.b64decode(self.call("capture_screen")["content"][0]["data"]))
    def close(self):
        self.p.stdin.close()
        try: self.p.wait(5)
        except subprocess.TimeoutExpired: self.p.kill()

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("ini"); ap.add_argument("--wait", type=float, default=6)
    ap.add_argument("--shot"); ap.add_argument("--tools", action="store_true")
    ap.add_argument("--keys", help="lista separada por comas; Shift+a, Left, Return; w500 = esperar ms; start=segundos antes de teclear")
    ap.add_argument("--start", type=float, default=4); ap.add_argument("--gap", type=float, default=0.15)
    ap.add_argument("--mem", action="append", default=[])
    a = ap.parse_args()
    q = Q(a.ini)
    try:
        if a.tools: print(json.dumps([t["name"] for t in q.tools()["tools"]]))
        if a.keys:
            time.sleep(a.start)
            for k in a.keys.split(","):
                if k.startswith("w") and k[1:].isdigit(): time.sleep(int(k[1:])/1000); continue
                mods = [m for m in k.split("+")[:-1]]
                q.call("press_key", key=k.split("+")[-1], modifiers=mods) if mods else q.call("press_key", key=k)
                time.sleep(a.gap)
        time.sleep(a.wait)
        if a.shot: q.shot(a.shot)
        for m in a.mem:
            ad, ln = m.split(":"); print(ad, q.mem(int(ad, 0), int(ln, 0)).hex())
    finally:
        q.close()
