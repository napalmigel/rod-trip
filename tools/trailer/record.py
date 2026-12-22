"""Records the game's window (only it, whatever is in front of it; not while minimised) at 60 fps with the game's own
sound, on the graphics card's encoder.
    python tools/trailer/record.py out.mp4 SECONDS [--ffmpeg PATH] [--sdr]
The game draws in HDR when Windows does; an ordinary capture of that is burnt out. So by default the light is stored as a
log curve in 10 bits (log.glsl), and cut.py turns it back ("hdr" in shots.json); --sdr takes the picture as it is.
ffmpeg 8.1 or newer (gfxcapture); on an NVIDIA card use --codec hevc_nvenc."""
import argparse
import pathlib
import shutil
import subprocess
import sys
import threading
import time

HERE = pathlib.Path(__file__).resolve().parent
PIPE = 'bfsound'
LAG = 0.0                    # s the picture's clock runs behind (the encoder's own delay)


def game():
    """The game's process id."""
    out = subprocess.run(['powershell', '-NoProfile', '-Command',
                          "(Get-Process BeamNG.drive.x64 -ErrorAction SilentlyContinue | Where-Object MainWindowTitle | "
                          'Select-Object -First 1).Id'], capture_output=True, text=True).stdout.strip()
    if not out:
        sys.exit('the game is not running')
    return int(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('out')
    ap.add_argument('seconds', type=float)
    ap.add_argument('--ffmpeg', default=shutil.which('ffmpeg'))
    ap.add_argument('--codec', default='hevc_amf')
    ap.add_argument('--sdr', action='store_true')
    a = ap.parse_args()
    if not a.ffmpeg:
        sys.exit('no ffmpeg: --ffmpeg PATH')
    sound = subprocess.Popen(['powershell', '-NoProfile', '-MTA', '-File', str(HERE / 'gamesound.ps1'), '-ProcessId', str(game()),
                              '-Pipe', PIPE, '-Seconds', str(a.seconds + 5)], stdout=subprocess.PIPE, text=True)
    first = sound.stdout.readline().strip()             # (it compiles its C# first)
    if first != 'ready':
        sys.exit('sound: ' + first)
    grab = "gfxcapture=window_exe='BeamNG.drive.x64':capture_cursor=0:max_framerate=60"
    enc = ['-quality', 'quality', '-rc', 'cqp', '-qp_i', '16', '-qp_p', '18'] if 'amf' in a.codec else ['-cq', '18']
    if a.sdr:
        grab += ',vpp_amf=format=nv12' if 'amf' in a.codec else ',hwdownload,format=bgra,format=nv12'
    else:
        grab += ':output_fmt=rgbaf16,hwdownload,format=rgbaf16le,setparams=color_trc=bt709:color_primaries=bt709:colorspace=gbr:' \
                'range=pc,libplacebo=custom_shader_path=log.glsl:colorspace=bt709:color_primaries=bt709:color_trc=bt709:range=tv:' \
                'format=p010:tonemapping=clip:peak_detect=0:dithering=none'
        enc += ['-profile:v', 'main10']
    # The sound apart from the picture: fed to one ffmpeg, whichever is behind holds the other up, and frames are lost.
    # Each one's start is taken off the clock, and they're put together after.
    out = pathlib.Path(a.out).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    raw, pcm = out.with_suffix('.v.mkv'), out.with_suffix('.pcm')
    heard = {}

    def listen():
        with open(rf'\\.\pipe\{PIPE}', 'rb', buffering=0) as pipe, open(pcm, 'wb') as f:
            while chunk := pipe.read(1920):
                heard.setdefault('at', time.time() - len(chunk) / 192000)
                f.write(chunk)
    ear = threading.Thread(target=listen, daemon=True)
    ear.start()
    eye = subprocess.Popen([a.ffmpeg, '-hide_banner', '-loglevel', 'error', '-y', '-progress', 'pipe:1', '-stats_period', '0.05',
                            '-init_hw_device', 'vulkan', '-f', 'lavfi', '-i', grab, '-t', str(a.seconds), '-c:v', a.codec, *enc,
                            '-flush_packets', '1', str(raw)], cwd=HERE, stdout=subprocess.PIPE, text=True)
    began = None                                        # (a path with a colon can't be given to log.glsl: beside this)
    for line in eye.stdout:
        k, _, v = line.strip().partition('=')
        if k == 'out_time_us' and v.isdigit() and int(v) > 0:
            began = min(began or 1e18, time.time() - int(v) / 1e6)
    if eye.wait():
        sound.kill()
        sys.exit('ffmpeg failed')
    sound.kill()
    ear.join(5)
    late = heard.get('at', began) - began - LAG         # (s the sound began after the picture)
    cut = ['-ss', f'{-late:.3f}'] if late < 0 else ['-itsoffset', f'{late:.3f}']
    r = subprocess.run([a.ffmpeg, '-hide_banner', '-loglevel', 'error', '-y', '-i', str(raw), '-f', 's16le', '-ar', '48000',
                        '-ch_layout', 'stereo', *cut, '-i', str(pcm), '-map', '0:v', '-map', '1:a', '-t', str(a.seconds), '-c:v',
                        'copy', *(['-tag:v', 'hvc1'] if 'hevc' in a.codec else []), '-c:a', 'aac', '-b:a', '256k', str(out)])
    raw.unlink(missing_ok=True)
    pcm.unlink(missing_ok=True)
    print(f'{out}: sound {late:+.2f} s' if r.returncode == 0 else 'joining them failed')
    sys.exit(r.returncode)


if __name__ == '__main__':
    main()
