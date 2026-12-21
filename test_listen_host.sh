#!/bin/bash
# `--host`: localstripe listens on exactly the address given. Started on
# 127.0.0.1, it answers there and on no other address of this host; started
# with the default, it answers on a non-loopback address too, which is the
# control that shows the probe can reach one.
#
#   bash test_listen_host.sh     (needs python3 with aiohttp, curl and ip)

set -u

PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
ADDR=$(ip -o -4 addr show scope global | awk '{split($4, a, "/"); print a[1]; exit}')
[ -n "$ADDR" ] || { echo "FAIL: no non-loopback IPv4 address to probe"; exit 1; }
STATE=$(mktemp -d)
fail=0
pid=""

answers() { curl -s -o /dev/null --max-time 2 "http://$1:$PORT/js.stripe.com/v3/"; }

run() {
    LOCALSTRIPE_STATE_PATH="$STATE/store.pickle" python3 -m localstripe.server --from-scratch --port "$PORT" "$@" \
        >"$STATE/server.log" 2>&1 &
    pid=$!
    for _ in $(seq 1 60); do answers 127.0.0.1 && return 0; sleep 0.5; done
    echo "FAIL: localstripe $* did not answer on 127.0.0.1:$PORT"; cat "$STATE/server.log"; return 1
}
stop() { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; }
trap stop EXIT

run --host 127.0.0.1 || exit 1
if answers "$ADDR"; then echo "FAIL: --host 127.0.0.1 answers on $ADDR"; fail=1; else echo "ok: --host 127.0.0.1 is not reachable on $ADDR"; fi
stop

run || exit 1
if answers "$ADDR"; then echo "ok: the default (every interface) answers on $ADDR"; else echo "FAIL: the default does not answer on $ADDR"; fail=1; fi
stop

exit $fail
