#!/bin/bash
# every test of the notification watcher, about 90 s and then the wait for 60 s without a hand (at most 8 minutes; not away = failed, not skipped)
# sh tests/run_notices.sh          under the lease macro-recorder
cd "$(dirname "$0")/.." || exit 1
echo "$(date '+%d.%m.%Y %H:%M:%S') $(git rev-parse --short HEAD) app v$(curl -s 127.0.0.1:8829/status | python3 -c 'import json,sys;print(json.load(sys.stdin)["version"])')"
BAD=0
python3 tests/test_notices.py plain ask buttons off || BAD=1
python3 tests/test_notices_app.py || BAD=1
for i in $(seq 240); do
  n=$(ioreg -c IOHIDSystem -d 4 | awk -F'= ' '/"HIDIdleTime"/{print int($2/1e9); exit}'); l=$(ioreg -n Root -d1 -a | plutil -extract IOConsoleLocked raw -)
  [ "$n" -ge 60 ] && [ "$l" = false ] && break; sleep 2
done
echo "hands off for $n s, screen locked: $l"
if [ "$n" -ge 60 ] && [ "$l" = false ]; then
  takeover run --who npw --what 'Notification test, 3 seconds' --deadline 10 -- python3 tests/test_notices_app.py open || BAD=1
else echo "FAIL  opened: he was at the Mac, not run"; BAD=1; fi
[ $BAD = 0 ] && echo "ALL PASS" || echo "NOT ALL PASS"; exit $BAD
