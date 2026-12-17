import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch


SCRIPT_PATH = Path(__file__).resolve().parents[1] / "codex-presence.py"
SPEC = importlib.util.spec_from_file_location("codex_presence", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
codex_presence = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = codex_presence
SPEC.loader.exec_module(codex_presence)


class CodexPresenceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary_directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary_directory.cleanup)
        root = Path(self.temporary_directory.name)
        self.output_path = root / "Inputs" / "codex.json"
        self.patches = [
            patch.object(codex_presence, "INPUT_PATH", self.output_path),
            patch.object(codex_presence, "SUPPORT_PATH", root),
            patch.object(codex_presence, "UPDATE_LOCK_PATH", root / ".update.lock"),
            patch.object(codex_presence, "LOCK_PATH", root / ".heartbeat.lock"),
        ]
        for active_patch in self.patches:
            active_patch.start()
            self.addCleanup(active_patch.stop)

    def test_prompt_and_tool_events_write_allowlisted_generic_values(self) -> None:
        secret_text = "private prompt, command, path, and thread title"
        self.assertTrue(
            codex_presence.handle_event(
                {
                    "hook_event_name": "UserPromptSubmit",
                    "prompt": secret_text,
                    "cwd": secret_text,
                    "session_id": secret_text,
                },
                now=100,
                start_heartbeat=False,
            )
        )
        self.assertTrue(
            codex_presence.handle_event(
                {
                    "hook_event_name": "PreToolUse",
                    "tool_name": secret_text,
                    "tool_input": {"command": secret_text},
                },
                now=110,
                start_heartbeat=False,
            )
        )

        snapshot = json.loads(self.output_path.read_text())
        self.assertEqual(
            snapshot,
            {"status": "tool", "detail": "Using a tool", "updatedAt": 110, "startedAt": 100},
        )
        self.assertFalse(any(value in self.output_path.read_text() for value in (secret_text, "command", "cwd", "session_id")))

    def test_permission_wait_planning_and_finished_transitions(self) -> None:
        codex_presence.handle_event(
            {"hook_event_name": "UserPromptSubmit", "permission_mode": "plan"},
            now=100,
            start_heartbeat=False,
        )
        snapshot = codex_presence.read_snapshot()
        self.assertEqual(snapshot["detail"], "Planning")

        codex_presence.handle_event({"hook_event_name": "PermissionRequest"}, now=120, start_heartbeat=False)
        snapshot = codex_presence.read_snapshot()
        self.assertEqual(snapshot["status"], "waiting")
        self.assertEqual(snapshot["detail"], "Waiting for approval")
        self.assertEqual(snapshot["startedAt"], 100)

        codex_presence.handle_event({"hook_event_name": "Stop", "last_assistant_message": "private"}, now=130, start_heartbeat=False)
        snapshot = codex_presence.read_snapshot()
        self.assertEqual(snapshot["status"], "finished")
        self.assertEqual(snapshot["detail"], "Finished")
        self.assertEqual(snapshot["startedAt"], 100)
        self.assertNotIn("private", self.output_path.read_text())

    def test_compaction_and_subagent_details_are_generic(self) -> None:
        cases = {
            "PreCompact": ("thinking", "Compacting context"),
            "SubagentStart": ("tool", "Delegating work"),
            "SubagentStop": ("thinking", "Reviewing work"),
        }
        for event_name, expected in cases.items():
            with self.subTest(event_name=event_name):
                codex_presence.handle_event(
                    {"hook_event_name": event_name, "agent_type": "private name"},
                    now=200,
                    start_heartbeat=False,
                )
                snapshot = codex_presence.read_snapshot()
                self.assertEqual((snapshot["status"], snapshot["detail"]), expected)
                self.assertNotIn("private name", self.output_path.read_text())

    def test_session_start_and_end_publish_idle_without_started_time(self) -> None:
        codex_presence.handle_event({"hook_event_name": "UserPromptSubmit"}, now=100, start_heartbeat=False)
        codex_presence.handle_event({"hook_event_name": "SessionEnd"}, now=120, start_heartbeat=False)

        self.assertEqual(
            codex_presence.read_snapshot(),
            {"status": "idle", "detail": "Idle", "updatedAt": 120},
        )

    def test_heartbeat_does_not_revive_finished_state(self) -> None:
        codex_presence.handle_event({"hook_event_name": "UserPromptSubmit"}, now=100, start_heartbeat=False)
        codex_presence.handle_event({"hook_event_name": "Stop"}, now=110, start_heartbeat=False)

        self.assertTrue(codex_presence.heartbeat_tick(now=200))
        snapshot = codex_presence.read_snapshot()
        self.assertEqual(snapshot["status"], "finished")
        self.assertEqual(snapshot["detail"], "Finished")
        self.assertEqual(snapshot["updatedAt"], 200)

    def test_finished_transitions_to_idle_after_display_window(self) -> None:
        codex_presence.handle_event({"hook_event_name": "UserPromptSubmit"}, now=100, start_heartbeat=False)
        codex_presence.handle_event({"hook_event_name": "Stop"}, now=110, start_heartbeat=False)

        _, previous_status, finished_since, _ = codex_presence.refresh_heartbeat(120, None, None)
        self.assertEqual(previous_status, "finished")
        self.assertEqual(finished_since, 120)

        _, previous_status, finished_since, _ = codex_presence.refresh_heartbeat(
            120 + codex_presence.FINISHED_DISPLAY_SECONDS,
            previous_status,
            finished_since,
        )

        self.assertEqual(previous_status, "idle")
        self.assertIsNone(finished_since)
        self.assertEqual(
            codex_presence.read_snapshot(),
            {
                "status": "idle",
                "detail": "Idle",
                "updatedAt": 120 + codex_presence.FINISHED_DISPLAY_SECONDS,
            },
        )

    def test_idle_state_stays_fresh_while_codex_is_open(self) -> None:
        codex_presence.handle_event({"hook_event_name": "SessionStart"}, now=100, start_heartbeat=False)

        self.assertTrue(codex_presence.heartbeat_tick(now=130))
        self.assertEqual(
            codex_presence.read_snapshot(),
            {"status": "idle", "detail": "Idle", "updatedAt": 130},
        )

    def test_heartbeat_and_stop_updates_serialize(self) -> None:
        codex_presence.handle_event({"hook_event_name": "UserPromptSubmit"}, now=100, start_heartbeat=False)
        heartbeat_started = threading.Event()

        def update_heartbeat() -> None:
            heartbeat_started.set()
            codex_presence.heartbeat_tick(now=110)

        with codex_presence.update_lock():
            heartbeat_thread = threading.Thread(target=update_heartbeat)
            heartbeat_thread.start()
            self.assertTrue(heartbeat_started.wait(timeout=1))
            codex_presence.write_snapshot(
                {"status": "finished", "detail": "Finished", "updatedAt": 120, "startedAt": 100}
            )
        heartbeat_thread.join(timeout=2)

        self.assertFalse(heartbeat_thread.is_alive())
        self.assertEqual(codex_presence.read_snapshot()["status"], "finished")

    def test_unrecognized_event_does_not_create_or_change_snapshot(self) -> None:
        self.assertFalse(
            codex_presence.handle_event(
                {"hook_event_name": "Notification", "message": "private"},
                now=100,
                start_heartbeat=False,
            )
        )
        self.assertFalse(self.output_path.exists())


if __name__ == "__main__":
    unittest.main()
