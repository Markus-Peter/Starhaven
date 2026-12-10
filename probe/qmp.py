#!/usr/bin/env python3
"""Talk to a QEMU monitor socket.
   qmp.py <socket> shot <file.png>     screenshot
   qmp.py <socket> key <qcode> ...     press keys one after the other (ret, down, left, tab, y ...)"""
import json, socket, sys, time

path, action, args = sys.argv[1], sys.argv[2], sys.argv[3:]
sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
sock.settimeout(20)
sock.connect(path)
stream = sock.makefile("rw")

def call(execute, arguments=None):
    request = {"execute": execute}
    if arguments:
        request["arguments"] = arguments
    stream.write(json.dumps(request) + "\n")
    stream.flush()
    while True:
        reply = json.loads(stream.readline())
        if "return" in reply or "error" in reply:
            return reply

json.loads(stream.readline())            # greeting
call("qmp_capabilities")
if action == "shot":
    print(call("screendump", {"filename": args[0], "format": "png"}))
elif action == "key":
    for key in args:
        call("send-key", {"keys": [{"type": "qcode", "data": key}]})
        time.sleep(0.6)
