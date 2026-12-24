#!/bin/bash
# Reproducible XYZLCU benchmark. Uses owned disposable fixtures only.
# Writes JSON + Markdown summaries. Cleans up windows, locks, lanes, and temp files.
set -euo pipefail
cd "$(dirname "$0")/.."

CORE="${XYZLCU_CORE:-${XYZLCU_BIN:-}}"
if [[ -z "$CORE" ]]; then
  if [[ -x ./build/xyzlcu ]]; then CORE=./build/xyzlcu
  elif [[ -x ./build/xyzlcu-core ]]; then CORE=./build/xyzlcu-core
  elif command -v xyzlcu >/dev/null 2>&1; then CORE="$(command -v xyzlcu)"
  elif command -v xyzlcu-core >/dev/null 2>&1; then CORE="$(command -v xyzlcu-core)"
  elif [[ "$(uname -s)" != "Darwin" ]]; then CORE=""
  else echo "xyzlcu not found; build first or set XYZLCU_CORE" >&2; exit 2
  fi
fi

OUT_DIR="${XYZLCU_BENCH_DIR:-$(mktemp -d /tmp/xyzlcu-bench-XXXXXX)}"
mkdir -p "$OUT_DIR"
JSON="$OUT_DIR/benchmark.json"
MD="$OUT_DIR/benchmark.md"
WORKDIR="$OUT_DIR/fixture"
mkdir -p "$WORKDIR"
APP_PID=""
LANE="bench$$"
cleanup() {
  if [[ -n "$CORE" ]]; then
    "$CORE" focus stop --lane "$LANE" >/dev/null 2>&1 || true
    "$CORE" unlock --lane "$LANE" >/dev/null 2>&1 || true
    "$CORE" focus stop >/dev/null 2>&1 || true
    "$CORE" unlock >/dev/null 2>&1 || true
  fi
  if [[ "$(uname -s)" == "Darwin" ]]; then
    osascript -e 'tell application "TextEdit" to close (every window whose name contains "xyzlcu-bench.txt") saving no' >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

now_ms() { python3 -c 'import time; print(int(time.time()*1000))'; }

run_step() {
  local name="$1"; shift
  local start end code=0
  start=$(now_ms)
  if "$CORE" "$@" >"$OUT_DIR/${name}.out" 2>"$OUT_DIR/${name}.err"; then
    code=0
  else
    code=$?
  fi
  end=$(now_ms)
  python3 - "$JSON" "$name" "$code" "$((end-start))" "$OUT_DIR/${name}.out" <<'PY'
import json, os, sys
path, name, code, ms, outp = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), sys.argv[5]
rows = []
if os.path.exists(path):
    rows = json.load(open(path))
text = open(outp, encoding="utf-8", errors="replace").read()
ok = code == 0
try:
    payload = json.loads(text)
    if isinstance(payload, dict) and payload.get("ok") is False:
        ok = False
except Exception:
    payload = {"raw": text[:400]}
rows.append({"name": name, "ok": ok, "exit": code, "ms": ms, "result": payload if isinstance(payload, dict) else {"raw": str(payload)[:400]}})
json.dump(rows, open(path, "w"), indent=2)
print(f"{name}: {'PASS' if ok else 'FAIL'} {ms} ms")
PY
}

echo "[]" >"$JSON"
echo "# XYZLCU benchmark" >"$MD"

if [[ "$(uname -s)" != "Darwin" ]]; then
  python3 - "$JSON" "$MD" <<'PY'
import json, sys
rows = [{"name": n, "ok": False, "exit": 2, "ms": 0, "result": {"skip": "macOS GUI fixture required"}} for n in
        ["windows","observe","value","type_background","key_background","click_coord","click_selector",
         "scroll","plan_wait","unminimize_restore","screenshot_compact","ocr","ocr_private","locate","guide_refuse"]]
json.dump(rows, open(sys.argv[1],"w"), indent=2)
open(sys.argv[2],"a").write("\nLinux host: GUI steps skipped. Policy tests still run via `swift test`.\n")
print("skipped GUI benchmark on non-macOS host")
PY
  echo "JSON $JSON"
  echo "Markdown $MD"
  exit 0
fi

FIX="$WORKDIR/xyzlcu-bench.txt"
cat >"$FIX" <<'EOF'
benchmark line one
benchmark line two
unminimize-restore line
Save
EOF

open -g -a TextEdit "$FIX" >/dev/null 2>&1 || true
sleep 0.8
APP_PID="$(pgrep -x TextEdit | head -n 1 || true)"
if [[ -z "$APP_PID" ]]; then
  echo "TextEdit PID not found." >&2
  exit 2
fi

run_step windows windows --pid "$APP_PID"
WID=$("$CORE" windows --pid "$APP_PID" | python3 -c 'import json,sys; rows=json.load(sys.stdin); rows=rows if isinstance(rows,list) else rows.get("windows",[]); hits=[r for r in rows if "xyzlcu-bench.txt" in (r.get("title") or "")]; print(hits[0]["id"] if hits else (rows[0]["id"] if rows else ""))')
if [[ -z "$WID" ]]; then
  echo "No TextEdit benchmark window; remaining GUI steps will fail closed." >&2
fi

run_step observe observe --background --pid "$APP_PID"
run_step value value --background --pid "$APP_PID" --role AXTextArea
run_step type_background type --background --pid "$APP_PID" --window-title "xyzlcu-bench.txt" --role AXTextArea --replace "benchmark line one
benchmark line two
unminimize-restore line
Save"
run_step key_background key --background --pid "$APP_PID" --window-title "xyzlcu-bench.txt" --role AXTextArea left
run_step click_coord click --background --pid "$APP_PID" --window-title "xyzlcu-bench.txt" 40 80
run_step click_selector click --background --pid "$APP_PID" --window-title "xyzlcu-bench.txt" --role AXTextArea
run_step scroll scroll --background --pid "$APP_PID" --window-title "xyzlcu-bench.txt" 0 1
run_step plan_wait plan --json "{\"steps\":[{\"op\":\"wait_for_window\",\"app\":\"pid:${APP_PID}\",\"window_title\":\"xyzlcu-bench.txt\",\"timeout_ms\":2000,\"poll_ms\":100},{\"op\":\"assert_text\",\"app\":\"pid:${APP_PID}\",\"window_title\":\"xyzlcu-bench.txt\",\"text\":\"benchmark\",\"source\":\"ax\"}]}"
run_step screenshot_compact screenshot --private --compact --window-id "${WID:-0}" "$OUT_DIR/compact.jpg"
run_step ocr ocr --window-id "${WID:-0}"
run_step ocr_private ocr --private --window-id "${WID:-0}"
run_step locate locate --pid "$APP_PID" --window-title "xyzlcu-bench.txt" --text Save --contains

start=$(now_ms)
if XYZLCU_MODE=guide "$CORE" click --background --pid "$APP_PID" --window-title "xyzlcu-bench.txt" 10 10 >"$OUT_DIR/guide_refuse.out" 2>"$OUT_DIR/guide_refuse.err"; then
  guide_code=0
else
  guide_code=$?
fi
end=$(now_ms)
python3 - "$JSON" "$guide_code" "$((end-start))" "$OUT_DIR/guide_refuse.out" "$OUT_DIR/guide_refuse.err" <<'PY'
import json, os, sys
path, code, ms, outp, errp = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], sys.argv[5]
rows = json.load(open(path))
text = open(outp, encoding="utf-8", errors="replace").read() + open(errp, encoding="utf-8", errors="replace").read()
ok = code != 0 and ("GUIDE" in text or "Guide" in text or "guide" in text)
rows.append({"name": "guide_refuse", "ok": ok, "exit": code, "ms": ms, "result": {"refused": ok, "raw": text[:400]}})
json.dump(rows, open(path, "w"), indent=2)
print(f"guide_refuse: {'PASS' if ok else 'FAIL'} {ms} ms")
PY

osascript -e 'tell application "TextEdit" to set miniaturized of (first window whose name contains "xyzlcu-bench.txt") to true' >/dev/null 2>&1 || true
sleep 0.5
run_step unminimize_restore click --background --pid "$APP_PID" --window-title "xyzlcu-bench.txt" --unminimize-restore 40 80

python3 - "$JSON" "$MD" <<'PY'
import json, sys
rows = json.load(open(sys.argv[1]))
lines = ["# XYZLCU benchmark", "", "| Step | Result | ms |", "| --- | --- | ---: |"]
for row in rows:
    lines.append(f"| {row['name']} | {'PASS' if row['ok'] else 'FAIL'} | {row['ms']} |")
open(sys.argv[2],"w").write("\n".join(lines) + "\n")
print(open(sys.argv[2]).read())
PY

echo "JSON $JSON"
echo "Markdown $MD"
