"""glib.py - round-3 shim: the reviewer's round-2 probe scripts, run against base / r2 / fix guards (h.py)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from h import run, short, DEL, HOMEDIR, HM, RM, RF  # noqa: F401
MARK = "# guardrails" + ":allow reviewer-r2-probe"
