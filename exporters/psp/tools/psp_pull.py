#!/usr/bin/env python3
"""Pull OneShot logs from a physical PSP over PSPLINK USBHostFS.

The PSP side is the PSPLINK launcher from ``tools/psplink``.  It exposes the
Memory Stick through USBHostFS; this helper starts the PC half, asks the PSP
shell which files exist, copies the selected files to ``host0:`` and then
moves them into a normal results directory.

No wildcard expansion happens on the PSP side, so the directory is listed
first and the matching names are copied one by one.
"""

from __future__ import annotations

import argparse
import fnmatch
import os
import pty
import re
import select
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path

DEFAULT_REMOTE = "ms0:/PSP/OneShot"
DEFAULT_PATTERN = "perf-*.csv,boot.log,render-probe.log"
DEFAULT_PORT = 10000

# -rw-rw-rw-   123456 12-03-2026 18:00 perf-001-map2.csv
LIST_ENTRY = re.compile(
    r"^[-d][rwx-]{9}\s+(\d+)\s+\d{2}-\d{2}-\d{4}\s+\d{2}:\d{2}\s+(.+?)\s*$"
)
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


@dataclass(frozen=True)
class RemoteFile:
    name: str
    size: int


class PspLinkError(RuntimeError):
    pass


def split_patterns(value: str) -> tuple[str, ...]:
    patterns = tuple(part for part in re.split(r"[\s,]+", value.strip()) if part)
    return patterns or (DEFAULT_PATTERN,)


def parse_listing(text: str) -> list[RemoteFile]:
    """Return regular files from ``psplink ls`` output, ignoring shell noise."""
    files: list[RemoteFile] = []
    for raw in text.splitlines():
        line = ANSI.sub("", raw).replace("\r", "").rstrip()
        match = LIST_ENTRY.match(line)
        if not match:
            continue
        name = match.group(2).strip()
        if not name or name in (".", ".."):
            continue
        files.append(RemoteFile(name=name, size=int(match.group(1))))
    return files


def select_files(files: list[RemoteFile], patterns: tuple[str, ...]) -> list[RemoteFile]:
    selected = [
        item
        for item in files
        if any(fnmatch.fnmatchcase(item.name, pattern) for pattern in patterns)
    ]
    return sorted(selected, key=lambda item: item.name)


def resolve_tool(explicit: str | None, name: str) -> Path:
    if explicit:
        path = Path(explicit).expanduser()
        if path.is_file():
            return path
        raise PspLinkError(f"{name} not found: {path}")

    found = shutil.which(name)
    if found:
        return Path(found)

    pspdev = os.environ.get("PSPDEV")
    if pspdev:
        candidate = Path(pspdev).expanduser() / "bin" / name
        if candidate.is_file():
            return candidate

    raise PspLinkError(
        f"{name} not found; set PSPDEV or pass "
        f"{'--pspsh' if name == 'pspsh' else '--usbhostfs'}"
    )


def port_open(port: int, host: str = "127.0.0.1") -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.settimeout(0.2)
        return sock.connect_ex((host, port)) == 0


def start_usbhostfs(tool: Path, host_dir: Path, port: int, log_path: Path) -> subprocess.Popen:
    log = log_path.open("wb")
    try:
        proc = subprocess.Popen(
            [str(tool), "-b", str(port), str(host_dir)],
            stdin=subprocess.DEVNULL,
            stdout=log,
            stderr=subprocess.STDOUT,
        )
    finally:
        log.close()
    deadline = time.monotonic() + 5.0
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            detail = log_path.read_text(errors="replace").strip()
            raise PspLinkError(
                f"usbhostfs_pc exited with status {proc.returncode}: {detail[-500:]}"
            )
        if port_open(port):
            return proc
        time.sleep(0.05)
    proc.terminate()
    proc.wait(timeout=2)
    detail = log_path.read_text(errors="replace").strip()
    raise PspLinkError(
        f"usbhostfs_pc did not listen on 127.0.0.1:{port}: {detail[-500:]}"
    )


def wait_for_usb(log_path: Path, timeout: float = 12.0) -> None:
    """Wait until usbhostfs_pc has opened the PSP USB device."""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            text = log_path.read_text(errors="replace")
        except FileNotFoundError:
            text = ""
        if "Connected to device" in text:
            return
        if "Permission error" in text:
            raise PspLinkError(
                "usbhostfs_pc cannot open the PSP USB device; install "
                "50-psplink.rules or run it with the required permissions (see "
                f"{log_path})"
            )
        time.sleep(0.2)
    detail = log_path.read_text(errors="replace").strip() if log_path.exists() else ""
    raise PspLinkError(
        "PSPLINK did not connect over USB within "
        f"{timeout:.0f}s; start PSPLINK on the PSP and check the cable. Log: {detail[-500:]}"
    )


def _decode(data: bytes) -> str:
    return ANSI.sub("", data.decode("utf-8", errors="replace")).replace("\r", "")


def _read_quiet(master: int, proc: subprocess.Popen, timeout: float, quiet: float) -> str:
    chunks: list[bytes] = []
    deadline = time.monotonic() + timeout
    last_data = time.monotonic()
    while time.monotonic() < deadline:
        readable, _, _ = select.select([master], [], [], 0.1)
        if readable:
            try:
                chunk = os.read(master, 65536)
            except OSError:
                break
            if not chunk:
                break
            chunks.append(chunk)
            last_data = time.monotonic()
        elif time.monotonic() - last_data >= quiet:
            break
        if proc.poll() is not None and not readable:
            break
    return _decode(b"".join(chunks))


def list_remote(pspsh: Path, port: int, remote: str) -> tuple[list[RemoteFile], str]:
    """Run an interactive pspsh session under a pty so ls output is visible."""
    master, slave = pty.openpty()
    proc = subprocess.Popen(
        [str(pspsh), "-i", "127.0.0.1", "-p", str(port), "-h", os.devnull],
        stdin=slave,
        stdout=slave,
        stderr=slave,
        close_fds=True,
    )
    os.close(slave)
    output = ""
    try:
        # Let pspsh connect its stdout/stderr channels before sending a command.
        output += _read_quiet(master, proc, timeout=3.0, quiet=0.4)
        os.write(master, f"ls {remote}\n".encode())
        output += _read_quiet(master, proc, timeout=8.0, quiet=0.6)
        os.write(master, b"exit\n")
        output += _read_quiet(master, proc, timeout=2.0, quiet=0.2)
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=2)
        os.close(master)

    if not output.strip():
        raise PspLinkError("pspsh produced no output; is PSPLINK running and the USB cable connected?")
    if "Connection refused" in output or "Could not connect" in output:
        raise PspLinkError(
            "pspsh could not reach PSPLINK; start PSPLINK on the PSP and reconnect the USB cable"
        )
    if "Could not open directory" in output:
        raise PspLinkError(f"remote directory is missing: {remote}")
    if "Listing directory" not in output:
        raise PspLinkError(
            "PSPLINK did not answer the ls command; is the PSPLINK launcher running "
            "and is USB connected?"
        )
    return parse_listing(output), output


def copy_files(pspsh: Path, port: int, remote: str, files: list[RemoteFile], host_dir: Path) -> None:
    unsafe = [item.name for item in files if any(ch.isspace() for ch in item.name)]
    if unsafe:
        raise PspLinkError("PSPLINK shell cannot copy names with spaces: " + ", ".join(unsafe))
    commands = [
        f"cp {remote.rstrip('/')}/{item.name} host0:/" for item in files
    ]
    script = "\n".join(commands) + "\n"
    with tempfile.NamedTemporaryFile("w", suffix=".psp", delete=False) as handle:
        handle.write(script)
        script_path = Path(handle.name)
    try:
        proc = subprocess.run(
            [str(pspsh), "-i", "127.0.0.1", "-p", str(port), str(script_path)],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            errors="replace",
            timeout=120,
        )
    finally:
        script_path.unlink(missing_ok=True)

    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout or "").strip()
        raise PspLinkError(f"pspsh copy script failed ({proc.returncode}): {detail}")

    missing = [item.name for item in files if not (host_dir / item.name).is_file()]
    if missing:
        raise PspLinkError("copy failed for: " + ", ".join(missing))

    wrong_size = [
        item.name
        for item in files
        if (host_dir / item.name).stat().st_size != item.size
    ]
    if wrong_size:
        raise PspLinkError("size mismatch after copy: " + ", ".join(wrong_size))


def default_dest() -> Path:
    stamp = time.strftime("%Y%m%d-%H%M%S")
    return Path(__file__).resolve().parents[1] / "results" / "hardware" / stamp


def run_pull(args: argparse.Namespace) -> int:
    pspsh = resolve_tool(args.pspsh, "pspsh")
    usbhostfs = resolve_tool(args.usbhostfs, "usbhostfs_pc")
    port = args.port

    if port_open(port):
        if not args.no_start:
            raise PspLinkError(
                f"127.0.0.1:{port} is already in use; stop the other usbhostfs_pc "
                "or pass --no-start with its --host-dir"
            )
    elif args.no_start:
        raise PspLinkError(
            f"usbhostfs_pc is not listening on 127.0.0.1:{port}; start it or omit --no-start"
        )

    host_dir = Path(args.host_dir).expanduser().resolve() if args.host_dir else Path(
        tempfile.mkdtemp(prefix="oneshot-psp-host-")
    )
    host_dir.mkdir(parents=True, exist_ok=True)
    log_path = host_dir / "usbhostfs.log"
    hostfs = None
    try:
        if not args.no_start:
            hostfs = start_usbhostfs(usbhostfs, host_dir, port, log_path)
            wait_for_usb(log_path)

        files, raw = list_remote(pspsh, port, args.remote)
        selected = select_files(files, split_patterns(args.pattern))
        if not selected:
            raise PspLinkError(
                f"no files matching {args.pattern!r} in {args.remote}; "
                f"psplink saw {len(files)} file(s)"
            )

        if args.dry_run:
            for item in selected:
                print(f"{item.name} ({item.size} bytes)")
            return 0

        copy_files(pspsh, port, args.remote, selected, host_dir)
        dest = Path(args.dest).expanduser() if args.dest else default_dest()
        if not dest.is_absolute():
            dest = Path.cwd() / dest
        dest.mkdir(parents=True, exist_ok=True)
        for item in selected:
            shutil.copy2(host_dir / item.name, dest / item.name)

        print(f"pulled {len(selected)} file(s) from {args.remote}")
        for item in selected:
            print(f"  {item.name} ({item.size} bytes)")
        print(f"destination: {dest}")
        if args.keep_host:
            print(f"usb host dir kept: {host_dir}")
        return 0
    finally:
        if hostfs is not None:
            hostfs.terminate()
            try:
                hostfs.wait(timeout=2)
            except subprocess.TimeoutExpired:
                hostfs.kill()
                hostfs.wait(timeout=2)
        if not args.keep_host and not args.host_dir:
            shutil.rmtree(host_dir, ignore_errors=True)


def run_shell(args: argparse.Namespace) -> int:
    pspsh = resolve_tool(args.pspsh, "pspsh")
    usbhostfs = resolve_tool(args.usbhostfs, "usbhostfs_pc")
    port = args.port

    if port_open(port):
        raise PspLinkError(
            f"127.0.0.1:{port} is already in use; stop the other usbhostfs_pc first"
        )

    host_dir = Path(args.host_dir).expanduser().resolve() if args.host_dir else Path(
        tempfile.mkdtemp(prefix="oneshot-psp-host-")
    )
    host_dir.mkdir(parents=True, exist_ok=True)
    hostfs = None
    try:
        hostfs = start_usbhostfs(usbhostfs, host_dir, port, host_dir / "usbhostfs.log")
        wait_for_usb(host_dir / "usbhostfs.log")
        print(f"USBHostFS: host0: -> {host_dir}")
        return subprocess.call(
            [str(pspsh), "-i", "127.0.0.1", "-p", str(port), "-h", os.devnull]
        )
    finally:
        if hostfs is not None:
            hostfs.terminate()
            try:
                hostfs.wait(timeout=2)
            except subprocess.TimeoutExpired:
                hostfs.kill()
                hostfs.wait(timeout=2)
        if not args.keep_host and not args.host_dir:
            shutil.rmtree(host_dir, ignore_errors=True)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Pull OneShot logs from a physical PSP over PSPLINK USBHostFS."
    )
    parser.add_argument("--remote", default=DEFAULT_REMOTE, help="PSP directory to read")
    parser.add_argument(
        "--pattern",
        default=DEFAULT_PATTERN,
        help=f"comma/space separated glob patterns (default: {DEFAULT_PATTERN})",
    )
    parser.add_argument(
        "--dest",
        help="destination directory (default: results/hardware/<timestamp>)",
    )
    parser.add_argument("--host-dir", help="persistent host0: directory")
    parser.add_argument("--port", type=int, default=DEFAULT_PORT, help="usbhostfs base port")
    parser.add_argument("--pspsh", help="path to pspsh")
    parser.add_argument("--usbhostfs", help="path to usbhostfs_pc")
    parser.add_argument(
        "--no-start",
        action="store_true",
        help="use an already running usbhostfs_pc instead of starting one",
    )
    parser.add_argument("--keep-host", action="store_true", help="keep the USB host directory")
    parser.add_argument("--dry-run", action="store_true", help="list matching files only")
    parser.add_argument("--shell", action="store_true", help="open an interactive pspsh instead")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.shell:
            return run_shell(args)
        return run_pull(args)
    except PspLinkError as exc:
        print(f"psp-pull: {exc}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("psp-pull: interrupted", file=sys.stderr)
        return 130


if __name__ == "__main__":
    raise SystemExit(main())
