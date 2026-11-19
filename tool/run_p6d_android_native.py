#!/usr/bin/env python3
"""Run P6-d against an explicitly selected emulator, including native Back keys."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--device', required=True)
parser.add_argument('--log', type=Path, required=True)
args = parser.parse_args()
sdk = Path(os.environ.get('ANDROID_SDK_ROOT', Path.home() / 'Library/Android/sdk'))
adb = shutil.which('adb') or str(sdk / 'platform-tools/adb')
root = Path(__file__).resolve().parents[1]
command = ['flutter', 'test', '--no-pub', '--no-uninstall',
           '--dart-define=P6D_NATIVE_BACK=true', 'integration_test/p6d_layout_test.dart',
           '-d', args.device]
args.log.parent.mkdir(parents=True, exist_ok=True)
back_keys = 0
with args.log.open('w') as log:
    process = subprocess.Popen(command, cwd=root, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, bufsize=1)
    for line in process.stdout:
        log.write(line)
        log.flush()
        if 'P6D_ANDROID_BACK_READY ' in line:
            subprocess.run([adb, '-s', args.device, 'shell', 'input', 'keyevent', '4'], check=True)
            back_keys += 1
            print(f'Native Android Back sent: {back_keys}', flush=True)
        elif 'P6D_PROGRESS ' in line or 'P6D_RESULT ' in line:
            print(line.rstrip(), flush=True)
    code = process.wait()
print(f'Flutter exit={code}; native Back keys={back_keys}')
raise SystemExit(code or (back_keys != 4))
