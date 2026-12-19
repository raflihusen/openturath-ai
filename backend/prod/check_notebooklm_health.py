#!/usr/bin/env python3
"""Standalone NotebookLM Master Session Healthcheck CLI (hus180402@gmail.com).

Usage:
  check_notebooklm_health.py            # Live check 6 active + all 24 official Master IDs
  check_notebooklm_health.py --alert    # Live check + force Telegram alert if unhealthy
  check_notebooklm_health.py --reshare  # Live check + auto re-share all active & VIP users if healthy
"""
from __future__ import annotations

import json
import sys

_BACKEND_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _BACKEND_ROOT not in sys.path:
    sys.path.insert(0, _BACKEND_ROOT)

from prod.reaper_worker import run_session_healthcheck


if __name__ == "__main__":
    force = "--alert" in sys.argv
    do_reshare = "--reshare" in sys.argv
    result = run_session_healthcheck(force_alert=force, bypass_cache=True)
    print(json.dumps(result, indent=2))
    if not result.get("healthy"):
        sys.exit(1)
    if do_reshare:
        from prod.reshare_active_and_vip import run_reshare
        reshare_res = run_reshare(apply=True, notify=True)
        print(json.dumps({"reshare": reshare_res}, indent=2))
        sys.exit(0 if reshare_res.get("all_ok") else 1)
    sys.exit(0)
