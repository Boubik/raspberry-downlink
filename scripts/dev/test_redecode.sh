#!/bin/bash
# scripts/redecode.sh (v1.20.0) on a made-up station: a real weak ISS picture is decoded again and put
# on the site, a worse result leaves the old pictures, one runs at a time, and the web panel's
# commands answer. Run by check_syntax.sh; as root it runs as the user nobody.
set -u
repo="$(cd "$(dirname "$0")/../.." && pwd)"
for c in sqlite3 convert flock; do command -v $c >/dev/null || { echo "redecode tests: skipped (no $c)"; exit 0; }; done
if [ "$(id -u)" -eq 0 ]; then
  exec setpriv --reuid=nobody --regid=nogroup --clear-groups env PYTHONDONTWRITEBYTECODE=1 PATH="$PATH" bash "$0" "$@"
fi
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fail() { echo "FAIL: $1"; tail -20 "$t/log" 2>/dev/null; exit 1; }
export HOME="$t"
mkdir -p "$t/dl/tmp" "$t/img" "$t/audio/ISS" "$t/audio/NO-44"
cp -r "$repo/scripts" "$t/dl/scripts"
mkdir -p "$t/bin" "$t/audio/GEOSCAN-5"
cat > "$t/.raspberry-downlink.conf" <<C
export DOWNLINK_HOME=$t/dl IMAGE_OUTPUT=$t/img AMATEUR_AUDIO_OUTPUT=$t/audio DB_FILE=$t/db DOWNLINK_LOG=$t/log
export LOG_LEVEL=DEBUG KEEP_RECORDINGS=5 KEEP_DATA_RECORDINGS=3 LAT=0 LON=0 SATELLITES="ISS NO-44"
C
touch "$t/log"
sqlite3 "$t/db" "CREATE TABLE decoded_passes (id INTEGER PRIMARY KEY, file_path TEXT, pass_start INTEGER, stations INTEGER, sat_type INTEGER, img_count INTEGER, decoded INTEGER);
  INSERT INTO decoded_passes VALUES (7, 'amateur/ISS/2026-12-31/ISS-20261231-195719', 1798747039, 0, 3, 0, 0),
                                    (8, 'amateur/NO-44/2026-12-31/NO-44-20261231-100000', 1798711200, 0, 4, 0, 0),
                                    (9, 'amateur/GEOSCAN-5/2026-12-30/GEOSCAN-5-20261230-100000', 1798624800, 0, 3, 0, 0);"
b=ISS-20261231-195719
site="$t/img/amateur/ISS/2026-12-31/$b"; th="$t/img/thumb/amateur/ISS/2026-12-31/$b"
mkdir -p "$(dirname "$site")" "$(dirname "$th")"
cp "$repo/scripts/dev/fixtures/iss-robot36-weak.wav" "$t/audio/ISS/$b-437.550.wav"
cp "$repo/scripts/dev/fixtures/iss-robot36-weak.wav" "$t/audio/ISS/$b.wav"          # the APRS anchor's: not SSTV
cp "$t/audio/ISS/$b.wav" "$t/audio/NO-44/NO-44-20261231-100000.wav"
r="$t/dl/scripts/redecode.sh"
# the data decoder made up: as many pictures and frames as the files say
cat > "$t/dl/scripts/image_processors/digital_decode.py" <<'P'
import json, os, sys
from PIL import Image
out, home = sys.argv[5], os.environ['HOME']
n, frames = map(int, open(home + '/data').read().split())
open(sys.argv[sys.argv.index('--kiss') + 1], 'w').write('kiss %d' % frames)
for i in range(n):
    f = '%s-%d.png' % (out, i)
    Image.new('RGB', (64, 48), (i * 40, 90, 90)).save(f)
    print(json.dumps({'file': f, 'what': 'picture %d' % i}))
json.dump({'proto': 'geoscan', 'frames': frames, 'pictures': n, 'list': [{'what': 'p%d' % i} for i in range(n)]}, open(out + '-digital.json', 'w'))
print(json.dumps({'frames': frames, 'tlm': 0}))
P
printf '#!/bin/sh\n' > "$t/bin/gr_satellites"; chmod +x "$t/bin/gr_satellites"; export PATH="$t/bin:$PATH"
web() { echo "$2" | "$r" --web "$1"; }
row() { sqlite3 "$t/db" "SELECT sat_type, img_count, decoded FROM decoded_passes WHERE id = 7"; }

list=$("$r"); grep -q "1  $b .*sstv 437.550 " <<< "$list" || fail "the list: $list"
web status 7 | grep -q '"can": \["sstv 437.550"\], "running": 0' || fail "status: $(web status 7)"
web status 8 | grep -q '"can": \[\]' || fail "NO-44 has no SSTV or data: $(web status 8)"
web start 8 | grep -q '"error": "none"' || fail "start without a recording"
web start 99 | grep -q '"error": "gone"' || fail "start of a pass that is not there"
web start "7' OR 1=1" | grep -q '"error": "gone"' || fail "an id that is not a number"

web start 7 | grep -q '"ok": true' || fail "start"
web start 7 | grep -q '"error": "busy"' || fail "two at once"
web status 7 | grep -q '"running": 7' || fail "running: $(web status 7)"
for _ in $(seq 120); do web status 7 | grep -q '"busy": false' && break; sleep 1; done
web status 7 | grep -q '"state": "done".*"sstv": 1, "data": 0, "frames": 0, "kept": 0' || fail "the result: $(web status 7)"
[ -s "$site-SSTV_1.jpg" ] && [ -s "$th-SSTV_1.jpg" ] && [ -s "$th-website-thumbnail.jpg" ] || fail "the picture is not on the site"
[ "$(row)" == "3|1|1" ] || fail "the row: $(row)"

# two pictures from before and one now: the old ones stay
echo old > "$site-SSTV_1.jpg"; echo old > "$site-SSTV_2.jpg"
"$r" "$b" >/dev/null || fail "by name"
[ "$(cat "$site-SSTV_1.jpg" "$site-SSTV_2.jpg" | tr -d '\n')" == "oldold" ] || fail "a worse result replaced the pictures"
[ "$(row)" == "3|2|1" ] || fail "the row: $(row)"
web status 7 | grep -q '"kept": 1' || fail "kept not told"
[ -z "$(ls -d "$t"/dl/tmp/redecode.?????? 2>/dev/null)" ] || fail "the work folder stays"

# pictures and frames sent as data: more take the place, fewer don't
g=GEOSCAN-5-20261230-100000
gs="$t/img/amateur/GEOSCAN-5/2026-12-30/$g"
mkdir -p "$(dirname "$gs")" "$t/img/thumb/amateur/GEOSCAN-5/2026-12-30"
echo x > "$t/audio/GEOSCAN-5/$g-436.660.cs16"; touch -d '2 days ago' "$t/audio/GEOSCAN-5/$g-436.660.cs16"
data() { echo "$1" > "$t/data"; "$t/dl/scripts/redecode_digital.sh" "$g" >/dev/null || fail "data ($1)"; }
drow() { sqlite3 "$t/db" "SELECT sat_type, img_count, decoded FROM decoded_passes WHERE id = 9"; }
data "2 30"
[ -s "$gs-DIGI_2.jpg" ] && [ "$(drow)" == "3|2|1" ] || fail "data pictures: $(drow)"
data "1 40"
[ -s "$gs-DIGI_2.jpg" ] && grep -q '"frames": 30' "$gs-digital.json" && [ "$(drow)" == "3|2|1" ] || fail "fewer data pictures took the place"
data "3 35"
[ -s "$gs-DIGI_3.jpg" ] && grep -q '"frames": 35' "$gs-digital.json" && [ "$(drow)" == "3|3|1" ] || fail "more data pictures: $(drow)"
[ "$(cat "$t/audio/GEOSCAN-5/$g-436.660.kss")" == "kiss 35" ] || fail "the frames file"
[ "$t/audio/GEOSCAN-5/$g-436.660.kss" -nt "$t/log" ] && fail "the frames file looks newer than its pass"
[ -n "$(find "$t/audio/GEOSCAN-5" -name '*.kss' -mtime +0)" ] || fail "the frames file has not its pass's age"

# stopped half-way (a reboot): not "running" for ever
sed -i 's/"done"/"running"/' "$t/dl/tmp/redecode.json"
web status 7 | grep -q '"state": "error"' || fail "a stopped run still counts as running"
echo "redecode tests: passed"
