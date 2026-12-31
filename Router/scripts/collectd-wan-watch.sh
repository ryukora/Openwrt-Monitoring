#!/bin/sh
#
# Restart collectd after an internet outage or a WAN reconnect (new WAN IP).
# Runs as a service: /etc/init.d/collectd-wan-watch
# Log: logread -e collectd-wan-watch

CHECK_INTERVAL=15   # seconds between checks
FAIL_LIMIT=2        # failed checks in a row before it counts as an outage

log() {
    logger -t collectd-wan-watch "$*"
}

# Internet connectivity check
check_internet() {
    ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1 ||
    ping -c 1 -W 3 8.8.8.8 >/dev/null 2>&1
}

# Random delay between 30 and 300 seconds
# (hexdump, because OpenWrt's BusyBox has no "od" by default)
random_delay() {
    n="$(hexdump -n 2 -e '1/2 "%u"' /dev/urandom 2>/dev/null)"
    case "$n" in
        ""|*[!0-9]*) n=$$ ;;
    esac
    echo $(( n % 271 + 30 ))
}

# Current WAN IPv4 address (empty when WAN is down)
wan_ip() {
    WAN_IF=""
    WAN_ADDR=""
    network_flush_cache
    network_find_wan WAN_IF
    [ -n "$WAN_IF" ] && network_get_ipaddr WAN_ADDR "$WAN_IF"
    echo "$WAN_ADDR"
}

. /lib/functions/network.sh

# Initial connection state
was_down=0
fails=0
if ! check_internet; then
    was_down=1
    log "Internet is down at startup"
fi
last_ip="$(wan_ip)"

while true; do
    reason=""

    if check_internet; then
        fails=0
        ip="$(wan_ip)"

        if [ "$was_down" -eq 1 ]; then
            reason="Internet recovered"
        elif [ -n "$ip" ] && [ -n "$last_ip" ] && [ "$ip" != "$last_ip" ]; then
            # Reconnected so fast that no outage was noticed (e.g. PPPoE)
            reason="WAN IP changed"
        fi
        # First address seen (WAN had none at startup)
        [ -n "$last_ip" ] || last_ip="$ip"
    else
        fails=$((fails + 1))
        if [ "$was_down" -eq 0 ] && [ "$fails" -ge "$FAIL_LIMIT" ]; then
            was_down=1
            log "Internet disconnected"
        fi
    fi

    if [ -n "$reason" ]; then
        delay="$(random_delay)"
        log "$reason, waiting ${delay}s before restarting collectd"
        sleep "$delay"

        # Verify connectivity again after the delay
        if check_internet; then
            /etc/init.d/collectd restart
            log "Internet is reachable, collectd restarted"
            was_down=0
            last_ip="$(wan_ip)"
        else
            log "Internet disconnected again, waiting for recovery"
            was_down=1
        fi
    fi

    sleep "$CHECK_INTERVAL"
done
