#!/bin/bash
# Test the production functions without sourcing common.sh (station setup side effects).
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
eval "$(sed -n '/^sat_gain() {$/,/^}$/p; /^is_2m() /p' "$root/scripts/common.sh")"
eval "$(sed -n '/^hz() /p' "$root/scripts/receive_sat.sh")"
sdr_gain() { printf '%s\n' 42.1; }
export LC_ALL=C
check() {
  local expected=$1 actual
  shift
  actual=$("$@")
  if [ "$actual" != "$expected" ]; then
    echo "$LC_ALL: $*: expected $expected, got $actual" >&2
    exit 1
  fi
}
tested=0
while IFS= read -r loc; do
  export LC_ALL="$loc"
  DEFAULT_GAIN=49.6 SAT_GAINS=
  check 49.6 sat_gain ISS 437.825
  check 42.1 sat_gain ISS 437.825 0
  SAT_GAINS="2m=28.0 70cm=32.8 ISS=43.9"
  check 43.9 sat_gain ISS 437.825 0
  check 28 sat_gain NO-44 145.825
  check 32.8 sat_gain SO-50 436.795
  DEFAULT_GAIN=60 SAT_GAINS=
  check 50 sat_gain ISS 437.825
  DEFAULT_GAIN=-1
  check 0 sat_gain ISS 437.825
  check 437825000 hz 437.825
  check 145800000 hz 145.800
  is_2m 145.8
  if is_2m 437.825; then exit 1; fi
  DEFAULT_GAIN=49.6
  gain=$(sat_gain ISS 437.825)
  python3 - "$gain" <<'PY'
import sqlite3, sys
c = sqlite3.connect(':memory:')
c.execute('CREATE TABLE test (gain REAL)')
c.execute('INSERT INTO test VALUES (' + sys.argv[1] + ')')
assert c.execute('SELECT gain FROM test').fetchone() == (49.6,)
PY
  echo "PASS: $loc"
  if [ "$(locale decimal_point)" = ',' ]; then tested=$((tested+1)); fi
done < <(locale -a | grep -Ei '^(C|cs_CZ\.(utf-?8)|de_DE\.(utf-?8)|fr_FR\.(utf-?8))$')
if [ "$tested" -eq 0 ]; then
  echo 'SKIP: no comma-decimal UTF-8 locale installed; install cs_CZ.UTF-8 to exercise the regression.'
  [ "${REQUIRE_COMMA_LOCALE:-0}" != 1 ] || exit 1
fi
