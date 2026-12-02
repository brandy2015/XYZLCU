"""Lifetime of the private AppKit fixture opened by a test harness."""
import json
import select
import uuid
from pathlib import Path


class FixtureProcess:
    def __init__(self, app, run_id):
        self.app = app
        self.run_id = run_id
        self.exits = None

    def watch_launch(self, launch):
        pid = launch["pid"]
        if not isinstance(pid, int) or pid <= 0 or Path(launch["bundlePath"]).resolve() != self.app:
            raise ValueError("Launch returned a different fixture")
        events = select.kqueue()
        try:
            event = select.kevent(pid, filter=select.KQ_FILTER_PROC,
                                  flags=select.KQ_EV_ADD | select.KQ_EV_ONESHOT,
                                  fflags=select.KQ_NOTE_EXIT)
            events.control([event], 0, 0)
        except BaseException:
            events.close()
            raise
        self.exits = events

    def command(self, operation):
        command_id = uuid.uuid4().hex
        tmp = self.app.parent / "command.new"
        tmp.write_text(json.dumps({"runID": self.run_id, "id": command_id, "operation": operation}))
        tmp.replace(self.app.parent / "command.json")
        return command_id

    def stop(self):
        if self.exits is None:
            return
        # LaunchServices owns the child. Watch the original process instance
        # instead of signalling a PID or assuming a submitted quit was read.
        if not self.exits.control(None, 1, 0):
            self.command("quit")
            if not self.exits.control(None, 1, 10):
                raise TimeoutError("Owned fixture did not exit after its private quit command")
        self.exits.close()
        self.exits = None
