#!/bin/bash
# Test the real modal termination path with a self-expiring local child.
# The test build omits the production CLI resolver and agent entry point.
set -euo pipefail
cd "$(dirname "$0")/../Integrations/AgentControlCenter"
ROOT=$(cd ../.. && pwd -P)
tmp=$(cd "${TMPDIR:-/tmp}" && pwd -P)
out=$(mktemp -d "$tmp/xyzlcu-exit.XXXXXXXX")
trap 'rm -rf "$out"' EXIT
app="$out/Exit.app"
mkdir -p "$app/Contents/MacOS"
cp -R Resources "$app/Contents/"
cp Info.plist "$app/Contents/"
plutil -replace CFBundleIdentifier -string com.xyztech.xyzlcu.quick.exit-test "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string Exit "$app/Contents/Info.plist"
cat ControlCenter.swift "$ROOT/scripts/fixtures/LoginItemChecks.swift" \
    "$ROOT/scripts/fixtures/QuickActionQuitFixture.swift" > "$out/Delegate.swift"
clang -std=c11 -D_DARWIN_C_SOURCE -Wall -Wextra -Werror "$ROOT/scripts/fixtures/QuickPlannerStub.c" \
    -o "$app/Contents/MacOS/OwnedStub"
# Reuse the production dependency list. Do not evaluate build.sh or install anything.
PROOF=()
while IFS= read -r file; do
    PROOF+=("$ROOT/Sources/IdentityProof/$file")
done < <(sed -n 's|^  "\$ROOT/Sources/IdentityProof/\([A-Za-z0-9_]*\.swift\)"$|\1|p' build.sh)
# Follow the same QuickAction*.swift inputs as the app. The fixture
# supplies its own host that can resolve only its disposable test stub.
PANEL=()
for file in QuickAction*.swift; do
    if [[ "$file" != QuickActionCodexHost.swift ]]; then
        PANEL+=("$file")
    fi
done
swiftc -swift-version 6 -warnings-as-errors -parse-as-library -target "$(uname -m)-apple-macos13" \
    -import-objc-header PermissionRequestBridge.h \
    "$out/Delegate.swift" L10n.swift UpdateMonitor.swift UpgradeRunner.swift LoginItemController.swift MenuViews.swift Onboarding.swift CodexRegistration.swift EscapeMonitor.swift \
    "${PANEL[@]}" "${PROOF[@]}" \
    -o "$app/Contents/MacOS/Exit"
codesign --force --deep --sign - "$app"
python3 -B - "$out" <<'PY'
from pathlib import Path
import subprocess
import sys
import time

root = Path(sys.argv[1])
binary = root / 'Exit.app/Contents/MacOS/Exit'

def require(condition, message):
    if not condition:
        raise SystemExit(message)

for mode in ('menu-control', 'login-item', 'panel-position', 'full-phrase', 'menu-progress', 'menu-stop', 'idle', 'resolving', 'active', 'stopped', 'resistant', 'laggard'):
    home, scratch = root / mode / 'home', root / mode / 'tmp'
    for directory in (home, scratch):
        directory.mkdir(mode=0o700, parents=True)
    (scratch / 'quit-fixture-mode').write_text(mode)
    env = dict(HOME=str(home), CFFIXED_USER_HOME=str(home), TMPDIR=str(scratch) + '/',
               PATH='/usr/bin:/bin:/usr/sbin:/sbin', LANG='en_US.UTF-8', XYZLCU_AUTOSTART='0', XYZLCU_DAEMON='0')
    if mode == 'menu-control':
        env['XYZLCU_CORE'] = str(binary.with_name('OwnedStub'))
    result = subprocess.run([binary, mode], env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            text=True, timeout=15, check=True)
    if mode == 'menu-control':
        rows = result.stdout.splitlines()
        require(len(rows) == 5 and all(row.startswith('CONTROL ') for row in rows)
                and not (scratch / 'started').exists() and not any(scratch.glob('xyzlcu-task-*')),
                'menu control, lock or main thread response failure')
        print(result.stdout, end='')
        continue
    if mode == 'login-item':
        rows = result.stdout.splitlines()
        require(len(rows) == 5 and all(row.startswith('LOGIN ') for row in rows)
                and not (scratch / 'started').exists() and not any(scratch.glob('xyzlcu-task-*')),
                'login item, app startup or isolation failure')
        print(result.stdout, end='')
        continue
    if mode == 'panel-position':
        rows = result.stdout.splitlines()
        require(len(rows) == 15 and all(line.startswith('PASS ') for line in rows) and
                'PASS the new progress strip returned to the moved position after viewing details' in rows and
                any('menu Stop kept 2/4' in line for line in rows) and
                (scratch / 'position-plan').read_text() == '1' and not (scratch / 'position-extra').exists() and
                not (scratch / 'started').exists() and not any(scratch.glob('xyzlcu-task-*')),
                'position after expansion, one practice plan, stopped at 2/4')
        print('POSITION offline 15 checks, 1 practice plan, moved strip, Stop at 2/4, scratch clear')
        continue
    if mode == 'full-phrase':
        rows = result.stdout.splitlines()
        require(len(rows) == 8 and all(line.startswith('PASS ') for line in rows) and
                (scratch / 'full-plan').read_text() == '1' and (scratch / 'full-item').read_text() == '1' and
                not (scratch / 'full-extra').exists() and not (scratch / 'started').exists() and
                not any(scratch.glob('xyzlcu-task-*')), 'full-text plan, pause and stop receipts')
        print('FULL-PHRASE offline 8 checks, 1 plan, 1 retained item, no third request, scratch clear')
        continue
    if mode == 'menu-progress':
        rows = result.stdout.splitlines()
        expected = ['SUMMARY detached=true routed=true newPanelVisible=false',
                    'PAUSE copied=true routed=true stillAvailable=true',
                    'RESTORE hidden=true compact=true sameTask=true staleRefused=true',
                    'RETURN samePosition=true foreground=true sameTask=true staleStopRefused=true',
                    'END currentPause=true stopped=true staleSummaryRefused=true currentReceipt=true']
        require(rows == expected and not (scratch / 'started').exists() and
                not any(scratch.glob('xyzlcu-task-*')), 'progress ownership or pre-dispatch failure')
        for row in rows:
            print('PROGRESS ' + row)
        continue
    if mode == 'menu-stop':
        expected = 'detached=true routed=true newActive=true newStopPresent=true currentStopped=true'
        require(result.stdout.strip() == expected and not (scratch / 'started').exists() and
                not any(scratch.glob('xyzlcu-task-*')), 'menu stop ownership or pre-dispatch failure')
        print(f'MENU {mode} {result.stdout.strip()}')
        continue
    fields = result.stdout.strip().split()
    require(len(fields) == 6 and fields[0] == mode, f'{mode} missing shutdown receipt')
    _, decision, child, dirs, ticks, ms = fields
    ticks, ms = int(ticks), int(ms)
    if mode == 'idle':
        require(decision == 'now' and not (scratch / 'started').exists(), 'idle exit must not start work')
    else:
        require(decision == 'later' and ticks > 0, f'{mode} blocked the modal loop')
    if mode == 'resolving':
        require((scratch / 'started').read_text() == 'resolving' and not (scratch / 'finished').exists(),
                'created work during shutdown')
    elif mode in ('active', 'stopped', 'resistant'):
        expected = 'terminate' if mode == 'resistant' else 'interrupt'
        require(child == expected and (scratch / 'finished').read_text() == expected, f'{mode} child still alive')
    if mode == 'laggard':
        require(child == 'pending' and dirs == '1' and 2500 <= ms < 3500, 'missed bounded exit or falsely cleaned')
        # The child ignores both signals. It always exits on its own. Wait
        # for its acknowledgement before discarding this test-only directory.
        deadline = time.monotonic() + 6
        marker = scratch / 'finished'
        while time.monotonic() < deadline:
            if marker.exists() and marker.read_text() == 'own-limit':
                break
            time.sleep(.02)
        else:
            raise SystemExit('fixture did not acknowledge its own limit')
    else:
        require(dirs == '0' and not any(scratch.glob('xyzlcu-task-*')), f'{mode} planner directory remained')
    print(f'PASS {mode} reply={decision} child={child} scratch={dirs} modalTicks={ticks} elapsedMs={ms}')
PY
