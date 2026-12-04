#!/usr/bin/env python3
"""Capture real simulator screens with an app/host handshake, never private user data."""
import os, json, subprocess, sys, time
from pathlib import Path

def run(*args):
    return subprocess.check_output(args, text=True).strip()

app, device_name, output = sys.argv[1:]
out = Path(output); out.mkdir(parents=True, exist_ok=True)
(out / 'scope.json').write_text(os.environ.get('VISUAL_EXPECTED_DEVICES', '[]'))
types = json.loads(run('xcrun', 'simctl', 'list', 'devicetypes', '-j'))['devicetypes']
kind = next((d['identifier'] for d in types if d['name'] == device_name), None)
if not kind:
    raise SystemExit(f'Required device unavailable: {device_name}; no silent substitution')
runtimes = json.loads(run('xcrun', 'simctl', 'list', 'runtimes', '-j'))['runtimes']
# Some profiles, including iPhone Duo, ship only in specific runtimes.
available = sorted(runtimes, key=lambda r: tuple(map(int, r['version'].split('.'))), reverse=True)
runtime = next((r['identifier'] for r in available
                if r['isAvailable'] and r['name'].startswith('iOS')
                and any(d['identifier'] == kind for d in r.get('supportedDeviceTypes', []))), None)
if not runtime:
    raise SystemExit(f'Install an iOS runtime that supports {device_name}')
uid = run('xcrun', 'simctl', 'create', 'Pluki Visual Review', kind, runtime)
try:
    subprocess.run(['defaults', 'write', 'com.apple.iphonesimulator', 'ConnectHardwareKeyboard', '-bool', 'NO'], check=True)
    run('xcrun', 'simctl', 'boot', uid)
    run('xcrun', 'simctl', 'bootstatus', uid, '-b')
    run('xcrun', 'simctl', 'status_bar', uid, 'override', '--time', '9:41', '--batteryState', 'charged', '--batteryLevel', '100')
    for key in ['DidShowContinuousPathIntroduction', 'UIKeyboardDidShowInternationalInfoIntroduction']:
        run('xcrun', 'simctl', 'spawn', uid, 'defaults', 'write', 'com.apple.keyboard.preferences', key, '-bool', 'YES')
    run('xcrun', 'simctl', 'install', uid, app)
    folder = Path(run('xcrun', 'simctl', 'get_app_container', uid, 'com.joseherrerias.plinka', 'data')) / 'Documents'
    driver_log = (out / 'driver.log').open('w')
    driver = subprocess.Popen(['xcodebuild', 'test', '-project', 'ios/VisualDriver/VisualDriver.xcodeproj', '-scheme', 'VisualDriver', '-destination', f'id={uid}', '-parallel-testing-enabled', 'NO', '-only-testing:VisualDriver/VisualDriver', 'CODE_SIGNING_ALLOWED=NO'], stdout=driver_log, stderr=subprocess.STDOUT)
    seen = set(); deadline = time.monotonic() + 600
    while time.monotonic() < deadline:
        if driver.poll() is not None and driver.returncode != 0:
            raise RuntimeError('Device rotation driver stopped; see driver.log')
        result = folder / 'visual-result.txt'
        if result.exists():
            message = result.read_text()
            (out / 'result.txt').write_text(message)
            if not message.startswith('PASS:') or len(seen) != 20:
                raise RuntimeError(f'{message}; captured {len(seen)}/20')
            break
        ready = folder / 'visual-ready.txt'
        if ready.exists():
            name = ready.read_text()
            if name and name not in seen:
                display = ['--display=1'] if device_name == 'iPhone Duo' else []
                run('xcrun', 'simctl', 'io', uid, 'screenshot', *display, str(out / (name + '.png')))
                seen.add(name)
                (folder / 'visual-ack.txt').write_text(name)
                print(f'{device_name}: {name}', flush=True)
        time.sleep(.3)
    else:
        raise TimeoutError('Visual tour timed out')
    if driver.wait(timeout=60) != 0:
        raise RuntimeError('Device orientation driver failed; see driver.log')
    (out / 'device.json').write_text(json.dumps({'device':device_name, 'runtime':runtime, 'screens':sorted(seen), 'expected_devices':json.loads(os.environ.get('VISUAL_EXPECTED_DEVICES', '[]'))}, indent=2))
finally:
    if 'driver' in locals() and driver.poll() is None: driver.terminate()
    subprocess.run(['xcrun','simctl','shutdown',uid], check=False)
    subprocess.run(['xcrun','simctl','delete',uid], check=False)
