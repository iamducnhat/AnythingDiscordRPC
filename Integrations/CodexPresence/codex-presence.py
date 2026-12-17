#!/usr/bin/env python3
"""Publish privacy-filtered Codex hook state for AnythingDiscordRPC."""

from __future__ import annotations

import fcntl
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from typing import Any


INPUT_PATH = (
    Path.home()
    / "Library"
    / "Application Support"
    / "AnythingDiscordRPC"
    / "Inputs"
    / "codex.json"
)
SUPPORT_PATH = INPUT_PATH.parent.parent
LOCK_PATH = SUPPORT_PATH / ".codex-presence-heartbeat.lock"
UPDATE_LOCK_PATH = SUPPORT_PATH / ".codex-presence-update.lock"
MAX_EVENT_BYTES = 32 * 1024 * 1024
HEARTBEAT_INTERVAL_SECONDS = 25
MAX_PARENT_DEPTH = 12

ACTIVE_STATUSES = {"active", "thinking", "tool", "waiting"}
HEARTBEAT_STATUSES = ACTIVE_STATUSES | {"finished", "idle"}
FINISHED_DISPLAY_SECONDS = 30
EVENT_STATES = {
    "SessionStart": ("idle", "Idle"),
    "SessionEnd": ("idle", "Idle"),
    "UserPromptSubmit": ("active", "Working"),
    "PreModelRequest": ("thinking", "Thinking"),
    "PostModelRequest": ("thinking", "Thinking"),
    "PreToolUse": ("tool", "Using a tool"),
    "PostToolUse": ("thinking", "Thinking"),
    "PermissionRequest": ("waiting", "Waiting for approval"),
    "PreCompact": ("thinking", "Compacting context"),
    "PostCompact": ("thinking", "Thinking"),
    "SubagentStart": ("tool", "Delegating work"),
    "SubagentStop": ("thinking", "Reviewing work"),
    "Stop": ("finished", "Finished"),
    "Interrupt": ("finished", "Interrupted"),
}


def read_snapshot() -> dict[str, Any] | None:
    try:
        with INPUT_PATH.open("rb") as snapshot_file:
            raw = snapshot_file.read(4097)
        if len(raw) > 4096:
            return None
        snapshot = json.loads(raw)
    except (OSError, UnicodeDecodeError, json.JSONDecodeError):
        return None
    return snapshot if isinstance(snapshot, dict) else None


def write_snapshot(snapshot: dict[str, Any]) -> None:
    INPUT_PATH.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    payload = json.dumps(snapshot, separators=(",", ":"), ensure_ascii=True).encode("utf-8")
    descriptor, temporary_path = tempfile.mkstemp(
        prefix=".codex-presence-",
        suffix=".tmp",
        dir=INPUT_PATH.parent,
    )
    try:
        os.fchmod(descriptor, 0o600)
        with os.fdopen(descriptor, "wb") as temporary_file:
            temporary_file.write(payload)
            temporary_file.flush()
            os.fsync(temporary_file.fileno())
        os.replace(temporary_path, INPUT_PATH)
    finally:
        try:
            os.unlink(temporary_path)
        except FileNotFoundError:
            pass


@contextmanager
def update_lock():
    SUPPORT_PATH.mkdir(parents=True, exist_ok=True, mode=0o700)
    flags = os.O_CREAT | os.O_RDWR
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    descriptor = os.open(UPDATE_LOCK_PATH, flags, 0o600)
    try:
        fcntl.flock(descriptor, fcntl.LOCK_EX)
        yield
    finally:
        try:
            fcntl.flock(descriptor, fcntl.LOCK_UN)
        finally:
            os.close(descriptor)


def build_snapshot(event_name: str, now: float) -> dict[str, Any] | None:
    state = EVENT_STATES.get(event_name)
    if state is None:
        return None

    status, detail = state
    snapshot: dict[str, Any] = {
        "status": status,
        "detail": detail,
        "updatedAt": now,
    }

    if status in ACTIVE_STATUSES:
        if event_name == "UserPromptSubmit":
            started_at = now
        else:
            previous = read_snapshot()
            started_at = previous.get("startedAt") if previous else None
            if not _is_finite_number(started_at):
                started_at = now
        snapshot["startedAt"] = started_at
    elif status == "finished":
        previous = read_snapshot()
        started_at = previous.get("startedAt") if previous else None
        if _is_finite_number(started_at):
            snapshot["startedAt"] = started_at

    return snapshot


def handle_event(event: dict[str, Any], now: float | None = None, start_heartbeat: bool = True) -> bool:
    event_name = event.get("hook_event_name")
    if not isinstance(event_name, str):
        return False
    timestamp = time.time() if now is None else now
    with update_lock():
        snapshot = build_snapshot(event_name, timestamp)
        if snapshot is None:
            return False
        if event.get("permission_mode") == "plan" and snapshot["status"] in {"active", "thinking"}:
            snapshot["detail"] = "Planning"
        write_snapshot(snapshot)
    if start_heartbeat and snapshot["status"] in HEARTBEAT_STATUSES:
        start_heartbeat_process()
    return True


def refresh_heartbeat(
    now: float,
    previous_status: str | None,
    finished_since: float | None,
) -> tuple[bool, str | None, float | None, float | None]:
    with update_lock():
        snapshot = read_snapshot()
        if snapshot is None or snapshot.get("status") not in HEARTBEAT_STATUSES:
            return False, previous_status, finished_since, None

        status = snapshot["status"]
        if status != previous_status:
            previous_status = status
            finished_since = now if status == "finished" else None
        if status == "finished" and finished_since is not None:
            if now - finished_since >= FINISHED_DISPLAY_SECONDS:
                snapshot = {"status": "idle", "detail": "Idle", "updatedAt": now}
                previous_status = "idle"
                finished_since = None
            else:
                snapshot["updatedAt"] = now
        else:
            snapshot["updatedAt"] = now
        write_snapshot(snapshot)
        return True, previous_status, finished_since, snapshot["updatedAt"]


def heartbeat_tick(now: float | None = None) -> bool:
    refreshed, _, _, _ = refresh_heartbeat(time.time() if now is None else now, None, None)
    return refreshed


def mark_idle_if_current(status: str | None, updated_at: float | None, now: float | None = None) -> None:
    if status not in HEARTBEAT_STATUSES or not _is_finite_number(updated_at):
        return
    with update_lock():
        snapshot = read_snapshot()
        if snapshot is not None and snapshot.get("status") == status and snapshot.get("updatedAt") == updated_at:
            idle = {"status": "idle", "detail": "Idle", "updatedAt": time.time() if now is None else now}
            write_snapshot(idle)


def read_hook_event() -> dict[str, Any] | None:
    raw = sys.stdin.buffer.read(MAX_EVENT_BYTES + 1)
    if len(raw) > MAX_EVENT_BYTES:
        return None
    try:
        event = json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError):
        return None
    return event if isinstance(event, dict) else None


def _is_finite_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _process_info(pid: int) -> tuple[int, str] | None:
    try:
        result = subprocess.run(
            ["/bin/ps", "-p", str(pid), "-o", "ppid=,comm="],
            check=False,
            capture_output=True,
            text=True,
            timeout=1,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    fields = result.stdout.strip().split(maxsplit=1)
    if result.returncode != 0 or len(fields) != 2:
        return None
    try:
        parent_pid = int(fields[0])
    except ValueError:
        return None
    return parent_pid, Path(fields[1]).name.casefold()


def find_codex_process(starting_pid: int) -> int | None:
    current_pid = starting_pid
    for _ in range(MAX_PARENT_DEPTH):
        process = _process_info(current_pid)
        if process is None:
            return None
        parent_pid, command_name = process
        if "codex" in command_name:
            return current_pid
        if parent_pid <= 1 or parent_pid == current_pid:
            return None
        current_pid = parent_pid
    return None


def start_heartbeat_process() -> None:
    codex_pid = find_codex_process(os.getppid())
    if codex_pid is None:
        return

    LOCK_PATH.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    flags = os.O_CREAT | os.O_RDWR
    if hasattr(os, "O_NOFOLLOW"):
        flags |= os.O_NOFOLLOW
    try:
        lock_descriptor = os.open(LOCK_PATH, flags, 0o600)
    except OSError:
        return

    try:
        try:
            fcntl.flock(lock_descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return

        environment = {
            "HOME": str(Path.home()),
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
        }
        try:
            subprocess.Popen(
                [sys.executable, str(Path(__file__).resolve()), "--heartbeat", str(codex_pid), str(lock_descriptor)],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                close_fds=True,
                pass_fds=(lock_descriptor,),
                start_new_session=True,
                env=environment,
            )
        except OSError:
            pass
    finally:
        os.close(lock_descriptor)


def run_heartbeat(codex_pid: int, lock_descriptor: int) -> None:
    previous_status: str | None = None
    finished_since: float | None = None
    last_updated_at: float | None = None
    try:
        while _is_codex_process_alive(codex_pid):
            now = time.time()
            refreshed, previous_status, finished_since, last_updated_at = refresh_heartbeat(
                now,
                previous_status,
                finished_since,
            )
            if not refreshed:
                return
            time.sleep(HEARTBEAT_INTERVAL_SECONDS)
        mark_idle_if_current(previous_status, last_updated_at)
    finally:
        try:
            os.close(lock_descriptor)
        except OSError:
            pass


def _is_codex_process_alive(pid: int) -> bool:
    process = _process_info(pid)
    return process is not None and "codex" in process[1]


def main() -> int:
    if len(sys.argv) == 4 and sys.argv[1] == "--heartbeat":
        try:
            run_heartbeat(int(sys.argv[2]), int(sys.argv[3]))
        except (OSError, ValueError):
            return 0
        return 0

    event = read_hook_event()
    event_name = event.get("hook_event_name") if event else None
    try:
        if event is not None:
            handle_event(event)
    except Exception:
        # Hooks must not disrupt the user's Codex action or expose event content.
        pass

    if event_name == "Stop":
        sys.stdout.write("{}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
