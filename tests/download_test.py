"""Run the media worker with real yt-dlp/FFmpeg and a local synthetic input only."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

repo = Path(__file__).resolve().parents[1]
local = Path.home()/'Library/Application Support/Marrow/yt-dlp/bin/yt-dlp'
tool = str(local) if os.access(local, os.X_OK) else shutil.which('yt-dlp')
if not tool:
    raise SystemExit('Install yt-dlp and ffmpeg to run this integration test')
with tempfile.TemporaryDirectory(prefix='marrow-download-') as tmp:
    root = Path(tmp).resolve()
    subprocess.run(['clang', '-O2', '-Wall', '-Wextra', '-Werror', '-fobjc-arc',
                    '-framework', 'AVFoundation', '-framework', 'Foundation', '-framework', 'Accelerate',
                    repo/'tests/download_test.m', '-o', root/'check'], check=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-i', repo/'fixtures/pulse.wav',
                    '-c:a', 'aac', root/'input.m4a'], check=True)
    for video, access in [('Test0Abcd_1', 'public'), ('Private0000', 'private')]:
        info = dict(id=video, title='Fixture pulse', channel='Local', duration=2,
                    availability=access, is_live=False, has_drm=False,
                    extractor='fixture', extractor_key='Fixture', webpage_url='https://example.invalid/test',
                    formats=[dict(format_id='one', acodec='mp4a.40.2', vcodec='none',
                                  ext='m4a', url=(root/'input.m4a').as_uri())])
        (root/f'{video}.json').write_text(json.dumps(info))
    # No network URL is passed on. Only the test shim enables file inputs,
    # using the generated fixture at a path it controls.
    shim = root/'yt-dlp'
    shim.write_text(f'''#!/usr/bin/env python3
import os, sys, time
from pathlib import Path
args = sys.argv[1:]
assert 'YOUTUBE_API_KEY' not in os.environ
assert all(i in args for i in ['--ignore-config', '--no-playlist', '--no-cookies', '--no-plugin-dirs'])
assert args[-2] == '--' and args[-1].startswith('https://www.youtube.com/watch?v=')
video = args[-1].split('=')[-1]
root = Path(__file__).parent
if video == 'Failure0000': sys.exit(1)
if video == 'Cancel00000':
    (root/'running').touch()
    time.sleep(10)
    sys.exit(1)
assert video in ['Test0Abcd_1', 'Private0000']
with (root/'calls').open('a') as stream: print(video, file=stream)
tool = {tool!r}
os.execv(tool, [tool, '--enable-file-urls', '--load-info-json', str(root/(video+'.json')), *args[:-2]])
''')
    shim.chmod(0o700)
    env = dict(os.environ, PATH=f"{root}:{os.environ['PATH']}", YOUTUBE_API_KEY='fake-test-value')
    subprocess.run([root/'check', root], env=env, check=True, timeout=50)
    assert (root/'calls').read_text().splitlines().count('Test0Abcd_1') == 5
