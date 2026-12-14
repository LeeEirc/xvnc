#!/usr/bin/env python3
"""Exercise two real Xvnc instances from the release archive."""

import os
import secrets
import select
import socket
import subprocess
import tempfile
from contextlib import contextmanager
from pathlib import Path


@contextmanager
def server(root, name):
    home = root / name
    home.mkdir(mode=0o700)
    auth = home / "auth"
    # FamilyWild, empty host and display, MIT cookie for this display only.
    auth.write_bytes(bytes.fromhex("ffff000000000012") + b"MIT-MAGIC-COOKIE-1"
                     + bytes.fromhex("0010") + secrets.token_bytes(16))
    auth.chmod(0o600)
    rfb = home / "rfb"
    env = dict(HOME=str(home), PATH="/opt/X11/bin:/usr/bin:/bin", XAUTHORITY=str(auth))
    args = [root / "xvnc/Xvnc", "-displayfd", "1", "-auth", auth, "-nolisten", "tcp",
            "-noreset", "-extension", "GLX", "-ld", "262144", "-rfbport", "-1",
            "-rfbunixpath", rfb, "-SecurityTypes", "None", "-UseIPv4=0", "-UseIPv6=0",
            "-AcceptCutText=0", "-SendCutText=0", "-AllowOverride=",
            "-AcceptSetDesktopSize=0", "-geometry", "1280x720", "-depth", "24", "-FrameRate", "12"]
    with subprocess.Popen(args, env=env, stdout=subprocess.PIPE) as process:
        try:
            if not select.select([process.stdout], [], [], 10)[0]:
                raise TimeoutError("Xvnc startup")
            number = int(process.stdout.readline())
            env["DISPLAY"] = f":{number}"
            with socket.socket(socket.AF_UNIX) as viewer:
                viewer.settimeout(3)
                viewer.connect(str(rfb))
                assert viewer.makefile("rb").readline() == b"RFB 003.008\n"
            yield env
        finally:
            process.terminate()
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()


def check_display(env, allowed=True):
    result = subprocess.run(["xwininfo", "-root"], env=env, capture_output=True, timeout=3)
    assert (result.returncode == 0) == allowed, (env["DISPLAY"], result.stderr)


os.chdir(Path(__file__).resolve().parent)
with tempfile.TemporaryDirectory() as work:
    arch = {"arm64": "arm64", "x86_64": "amd64"}[os.uname().machine]
    subprocess.run(["tar", "-xf", f"build/xvnc-darwin-{arch}.tar.gz", "-C", work], check=True)
    with server(Path(work), "one") as first:
        with server(Path(work), "two") as second:
            assert first["DISPLAY"] != second["DISPLAY"]
            check_display(first)
            check_display(second)
            check_display(dict(first, XAUTHORITY=second["XAUTHORITY"]), allowed=False)
        check_display(first)
        print("Independent X11 displays verified", first["DISPLAY"], second["DISPLAY"])
