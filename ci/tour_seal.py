# What travels between this PC and GitHub for the tournament (brief 447) is closed with AES-256 (openssl of Git).
# The key is 'TOUR_KEY' of the environment: never in a command line, never printed.
import os, shutil, subprocess

HEAD = b'Salted__'          # every sealed blob starts so (openssl -salt): the sender refuses anything else


def openssl():
    found = shutil.which('openssl')
    for p in (r'D:\Program Files\Git\usr\bin\openssl.exe', r'C:\Program Files\Git\usr\bin\openssl.exe'):
        found = found or (p if os.path.isfile(p) else None)
    if not found:
        raise RuntimeError('openssl is not found')
    return found


def _run(mode, data, key):
    args = [openssl(), 'enc', *mode, '-aes-256-cbc', '-md', 'sha256', '-pbkdf2', '-iter', '200000', '-salt', '-pass', 'env:TOUR_KEY']
    got = subprocess.run(args, input=data, capture_output=True, env=dict(os.environ, TOUR_KEY=key), timeout=600)
    if got.returncode:
        raise RuntimeError('openssl refused (wrong key or a broken file)')
    return got.stdout


def seal(data, key):
    if not key or len(key) < 20:
        raise RuntimeError('no key')
    return _run([], data, key)


def unseal(data, key):
    return _run(['-d'], data, key)
