#!/bin/bash
# rebuild the local copy
B=/usr/lib/postgresql/16/bin; D=/tmp/pgd
if ! sudo -u postgres $B/pg_ctl -D $D status >/dev/null 2>&1; then
 [ -d $D ] || { install -d -o postgres $D; sudo -u postgres $B/initdb -D $D -A trust >/dev/null; }
 sudo -u postgres $B/pg_ctl -D $D -o "-p 5544 -k /tmp" -l /tmp/pg.log -w start >/dev/null; fi
P="psql -h /tmp -p 5544 -U postgres -q -v ON_ERROR_STOP=1"
$P -d postgres -c "drop database if exists t" ; for r in anon authenticated service_role; do $P -d postgres -c "drop role if exists $r"; done; $P -d postgres -c "create database t"
S=${REPO:?set REPO to the frc-scouting folder}/sql
for f in stub.sql $S/install.sql $S/presets/watchdawg-2026.sql $S/upgrade-all-events.sql $S/test-2027.sql $S/test-2027-stats.sql $S/test-2027-public.sql $S/test-2027-plans.sql "$@"; do $P -d t -f $f >/tmp/o.log 2>/tmp/e.log || { echo "FAIL $f"; grep -v NOTICE /tmp/e.log | head; exit 1; }; echo ok $f; done
