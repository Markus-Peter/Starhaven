#!/usr/bin/env python3
"""Run a shell command in a QEMU guest through the guest agent socket.
   qga.py <socket> <timeout seconds> <command...>   prints output, exits with the command's status"""
import base64, json, socket, sys, time

path, limit, command = sys.argv[1], float(sys.argv[2]), " ".join(sys.argv[3:])

def call(sock, execute, arguments=None):
    request = {"execute": execute}
    if arguments is not None:
        request["arguments"] = arguments
    sock.sendall((json.dumps(request) + "\n").encode())
    data = b""
    while not data.endswith(b"\n"):
        chunk = sock.recv(65536)
        if not chunk:
            raise ConnectionError("agent closed the connection")
        data += chunk
    reply = json.loads(data.decode().strip().split("\n")[-1])
    if "error" in reply:
        raise RuntimeError(reply["error"])
    return reply["return"]

deadline = time.time() + limit
last = None
while time.time() < deadline:
    try:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(10)
        sock.connect(path)
        call(sock, "guest-sync", {"id": 4711})
        pid = call(sock, "guest-exec", {"path": "/bin/bash", "arg": ["-c", command], "capture-output": True})["pid"]
        while time.time() < deadline:
            status = call(sock, "guest-exec-status", {"pid": pid})
            if status["exited"]:
                for key in ("out-data", "err-data"):
                    if key in status:
                        sys.stdout.write(base64.b64decode(status[key]).decode(errors="replace"))
                sys.exit(status.get("exitcode", 1))
            time.sleep(1)
        break
    except (OSError, ConnectionError, RuntimeError, json.JSONDecodeError, socket.timeout) as error:
        last = error
        time.sleep(3)
print(f"qga: no result within {limit:.0f}s ({last})", file=sys.stderr)
sys.exit(124)
