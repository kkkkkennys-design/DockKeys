"""Optional local mode bridge for DockKeys on macOS."""

bl_info = {
    "name": "DockKeys Scene",
    "description": "Report this Blender process's mode to DockKeys on this Mac",
    "author": "DockKeys contributors",
    "version": (1, 0, 0),
    "blender": (4, 2, 0),
    "category": "Interface",
}

import json
import os
import sys
import tempfile
import time
from pathlib import Path

import bpy


_PID = os.getpid()
_PATH = Path.home() / "Library" / "Caches" / "DockKeys" / f"blender-{_PID}.json"
_last_mode = None
_next_heartbeat = 0.0


def _publish(mode):
    _PATH.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    # Write atomically so a concurrent DockKeys read sees a complete report.
    payload = {"pid": _PID, "mode": mode, "heartbeat": time.time()}
    temp = tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", dir=_PATH.parent, prefix=".mode-", delete=False
    )
    try:
        with temp:
            json.dump(payload, temp, separators=(",", ":"))
        os.replace(temp.name, _PATH)
    finally:
        Path(temp.name).unlink(missing_ok=True)


def _tick():
    global _last_mode, _next_heartbeat
    try:
        mode = bpy.context.mode
        if mode not in {"OBJECT", "EDIT_MESH", "SCULPT"}:
            mode = "OTHER"
        now = time.monotonic()
        if mode != _last_mode or now >= _next_heartbeat:
            _publish(mode)
            _last_mode = mode
            _next_heartbeat = now + 4.0
    except (OSError, AttributeError, ReferenceError, RuntimeError):
        # Blender can be between files, or the cache may be temporarily unavailable.
        _last_mode = None
        return 2.0
    return 0.2


def register():
    if sys.platform == "darwin" and not bpy.app.background and not bpy.app.timers.is_registered(_tick):
        bpy.app.timers.register(_tick, first_interval=0.1, persistent=True)


def unregister():
    global _last_mode
    if bpy.app.timers.is_registered(_tick):
        bpy.app.timers.unregister(_tick)
    if _last_mode is not None:
        _last_mode = None
        try:
            _PATH.unlink(missing_ok=True)
        except OSError:
            pass  # Stale reports expire in DockKeys.
