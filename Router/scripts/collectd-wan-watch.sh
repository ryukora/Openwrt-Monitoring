#!/bin/sh

# Internet connectivity check
check_internet() {
    ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1 ||
    ping -c 1 -W 3 8.8.8.8 >/dev/null 2>&1
}

# Random delay between 30 and 300 seconds
random_delay() {
    echo $(( $(od -An -N4 -tu4 /dev/urandom | tr -d ' ') % 271 + 30 ))
}

# Initial connection state
if check_internet; then
    was_down=0
else
    was_down=1
    logger -t collectd-wan-watch "Internet is down at startup"
fi

while true; do
    if check_internet; then

        # Internet has recovered after an outage
        if [ "$was_down" -eq 1 ]; then
            delay=$(random_delay)

            logger -t collectd-wan-watch \
                "Internet recovered, waiting ${delay}s before restarting collectd"

            sleep "$delay"

            # Verify connectivity again after the delay
            if check_internet; then
                /etc/init.d/collectd restart

                logger -t collectd-wan-watch \
                    "Internet is reachable, collectd restarted"

                was_down=0
            else
                logger -t collectd-wan-watch \
                    "Internet disconnected again, waiting for recovery"
            fi
        fi

    else
        if [ "$was_down" -eq 0 ]; then
            logger -t collectd-wan-watch "Internet disconnected"
        fi

        was_down=1
    fi

    sleep 15
done
