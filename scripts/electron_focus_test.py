#!/usr/bin/env python3
"""Exercise app-scoped AX against two windows in a disposable, sandboxed Electron app."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import uuid


ROOT = Path(__file__).resolve().parents[1]


def check(core, electron, report):
    executable = electron / 'Contents/MacOS/Electron'
    if not executable.is_file():
        raise ValueError('Pass a standalone Electron.app runtime with --electron')
    with tempfile.TemporaryDirectory(prefix='xyzlcu-electron-') as tmp:
        work = Path(tmp).resolve()
        nonce = uuid.uuid4().hex
        env = {k: v for k, v in os.environ.items() if not k.startswith('XYZLCU_')}
        env.update(XYZLCU_DAEMON='0', XYZLCU_PREWARM='0', XYZLCU_SOCKET=str(work / 'isolated.sock'),
                   XYZLCU_ELECTRON_FIXTURE=str(work), XYZLCU_ELECTRON_NONCE=nonce)
        host = work / 'host'
        subprocess.run(['swiftc', ROOT / 'scripts/fixtures/FixtureHost.swift', '-o', host], check=True)

        def call(*args, required=True):
            result = subprocess.run(args, env=env, text=True, capture_output=True, timeout=15)
            if required and result.returncode:
                raise ValueError((result.stdout or result.stderr).strip()[:800])
            return json.loads(result.stdout) if result.stdout.strip() else {}

        def until(label, test, seconds=8):
            deadline = time.monotonic() + seconds
            while time.monotonic() < deadline:
                if proc.poll() is not None:
                    raise ValueError(f'Electron exited with status {proc.returncode}')
                value = test()
                if value:
                    return value
                time.sleep(0.12)
            raise ValueError('Timed out waiting for ' + label)

        def observation():
            file = work / 'observed.json'
            return json.loads(file.read_text()) if file.is_file() else {}

        def fresh_windows():
            sample = observation()['sample']
            return until('a DOM snapshot after the AX command returned', lambda: (
                row['windows'] if (row := observation())['sample'] > sample + 1 else None))

        def background_unchanged():
            current = call(host, 'snapshot')
            for key in ('pointerX', 'pointerY', 'frontmostPID'):
                if current[key] != before[key]:
                    raise ValueError(f'{key} changed during isolated Electron test')

        if not call(core, 'check')['accessibility']:
            raise ValueError('Electron focus test requires existing Accessibility access')
        before = call(host, 'snapshot')
        focused = False
        fixture = ROOT / 'scripts/fixtures/electron_focus.cjs'
        proc = subprocess.Popen([executable, fixture, '--user-data-dir=' + str(work / 'profile'),
                                 '--disable-background-networking', '--use-mock-keychain'], env=env)
        try:
            observed = until('local Electron DOM fixture', observation)
            if observed['pid'] != proc.pid:
                raise ValueError('Fixture process identity mismatch')
            report['electron'] = observed['version']
            baseline = observed['windows']
            if (len(baseline) != 2 or baseline[0] != baseline[1] or baseline[0]['note'] != 'A🌍XX尾'
                    or any(w['field'] or w['saved'] or w['top'] or w['visible'] for w in baseline)):
                raise ValueError('Unexpected initial DOM state')
            expected_title = 'XYZLCU ' + nonce + ' A'
            win = until('owned Electron window', lambda: next((w for w in call(core, 'windows')
                        if w['pid'] == proc.pid and w['title'] == expected_title), None))
            background_unchanged()
            status = call(core, 'focus', 'start', '--pid', str(proc.pid), '--window-id', str(win['id']), '--no-border')
            focused = True
            if status['pid'] != proc.pid or status['windowId'] != win['id']:
                raise ValueError('Focus session identity mismatch')
            report['webAccessibility'] = status.get('webAccessibility')
            until('background web content', lambda: call(core, 'find', '--role', 'AXTextField', '--title',
                                                         'Review field', required=False).get('role'))
            report['passed'].append('found the background window’s HTML field through AX')
            call(core, 'set-text', '--via', 'ax', '--role', 'AXTextField', '--title', 'Review field', nonce)
            until('background DOM field edit', lambda: observation()['windows'][0]['field'] == nonce)
            report['passed'].append('independent DOM readback confirmed background text edit')
            call(core, 'click-el', '--role', 'AXImage', '--title', 'Save icon')
            until('nested save link activation', lambda: observation()['windows'][0]['saved'] == nonce)
            report['passed'].append('clicking the link’s child image ran the parent DOM handler')
            call(core, 'scroll-to', '--role', 'AXButton', '--title', 'Last note')
            until('last control inside the scroller viewport', lambda: observation()['windows'][0]['visible'])
            final = observation()['windows']
            if not final[0]['top'] or final[1] != baseline[1]:
                raise ValueError('Nested scroll or sibling window isolation failed')
            report['passed'].append('nested scroll revealed its target in the DOM viewport')
            report['passed'].append('the second window’s matching controls and scroll position were unchanged')
            background_unchanged()
            report['passed'].append('frontmost app and pointer remained unchanged')
            edit = ('--via', 'ax', '--role', 'AXTextArea', '--title', 'Inline note')
            call(core, 'press', '--role', 'AXButton', '--title', 'Select note text')
            until('fixture selection in focused text area', lambda: (
                (w := observation()['windows'][0])['noteFocused'] and w['selection'] == [3, 5]))
            report['selectedTextBeforeInsertion'] = call(core, 'value', '--role', 'AXTextArea',
                                                        '--title', 'Inline note').get('selectedText')
            result = call(core, 'insert', *edit, '中文')
            report['firstInsertion'] = {k: result.get(k) for k in ('route', 'verified')}
            first = fresh_windows()[0]
            report['firstInsertion'].update(text=first['note'], selection=first['selection'])
            if first['note'] != 'A🌍中文尾':
                raise ValueError('First insertion did not replace the selected text')
            result = call(core, 'insert', *edit, '!')
            second = fresh_windows()[0]
            report['secondInsertion'] = {'route': result.get('route'), 'text': second['note'], 'selection': second['selection']}
            if first['selection'] != [5, 5] or second['note'] != 'A🌍中文!尾' or second['selection'] != [6, 6]:
                raise ValueError('Second insertion landed outside the edited selection')
            final = fresh_windows()
            if final[1] != baseline[1]:
                raise ValueError('Insertion modified the sibling window')
            if final[0]['field'] != nonce or final[0]['saved'] != nonce or not final[0]['visible']:
                raise ValueError('Editing the note changed an unrelated control in the target window')
            background_unchanged()
            report['passed'].append('replaced a middle selection and continued inserting at the same caret')
        finally:
            try:
                if focused:
                    call(core, 'focus', 'stop', required=False)
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    try:
                        proc.wait(timeout=6)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait(timeout=3)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('core', type=Path)
    parser.add_argument('--electron', type=Path, required=True)
    parser.add_argument('--report', type=Path, required=True)
    args = parser.parse_args()
    core = args.core.resolve()
    report = {'version': subprocess.check_output([core, 'version'], text=True).strip(), 'passed': []}
    try:
        check(core, args.electron.resolve(), report)
    except Exception as exc:
        report['error'] = str(exc)
    args.report.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, ensure_ascii=False))
    raise SystemExit(int('error' in report))
