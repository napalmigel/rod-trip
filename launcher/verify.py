"""Is a downloaded RodTripLauncher.exe what this source makes? Builds it here (build.cmd) and compares the two, byte for byte. Two builds of the
same source differ in 20 bytes, which the compiler makes up anew each time: the time of the build, and a number of its own for each build.
    git checkout v0.4.0                                  (the version it came with)
    python launcher/verify.py path/to/RodTripLauncher.exe"""
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
BUILT = HERE.parent / 'dist' / 'RodTripLauncher.exe'


def differ(a, b):
    """What is different, or None: nothing but those 20 bytes."""
    if len(a) != len(b):
        return f'{len(a)} bytes and {len(b)} bytes'
    at = int.from_bytes(a[60:64], 'little') + 8                     # (where a program for Windows has the time it was built)
    others = [i for i in range(len(a)) if a[i] != b[i] and not at <= i < at + 4]
    if others and others[-1] - others[0] >= 16:                     # (the build's own number is 16 bytes in a row)
        return f'{len(others)} bytes differ, the first at {others[0]}'
    return None


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    theirs = pathlib.Path(sys.argv[1]).read_bytes()                 # (first: it may be the very one that is built anew)
    subprocess.run(['cmd', '/d', '/c', str(HERE / 'build.cmd')], check=True)
    wrong = differ(theirs, BUILT.read_bytes())
    sys.exit(f'Not what this source makes here: {wrong}' if wrong else print('The same.'))


if __name__ == '__main__':
    main()
