# Credit: [@benisai (GitHub)](https://github.com/benisai/)
  Support the original: [Openwrt-Monitoring](https://github.com/benisai/Openwrt-Monitoring)

## Intro
* This project consists of a few applications to help monitor your OpenWrt router with Grafana. You will need a decent router (anything from the last few years will work) with 256 MB-512 MB of RAM and 128 MB of flash.
* Supported OpenWrt versions:

  | OpenWrt | Package manager | Status |
  |---|---|---|
  | **25.12.x** and newer (latest) | `apk` | Supported |
  | **24.10.x** | `opkg` | Supported |
  | 23.05 / 22.03 | `opkg` | Should work, not tested |
  | 21.02 and older | `opkg` | Not supported anymore |

  `routersetup.sh` detects the package manager by itself, so the installation steps are the same for 24.x and 25.x.
* OpenWrt 22.03 and newer use **nftables (fw4)**. The old iptables-based tools (iptmon, wrtbwmon, the collectd *Firewall* plugin) do not work there.
  Per-device traffic now comes from **nlbwmon** (official OpenWrt package) through `nlbw2collectd`.
* Please keep in mind: I created this repo to store my project files and config so I can look back on them later (personal use). Feel free to use it.

<br>

* There are 2 scripts to help with the setup:
  * `serverSetup.sh` runs on your Linux Home Server (Ubuntu/Debian with Docker)
  * `routersetup.sh` runs on your OpenWrt router

<br>

```
* Here are some features of this project
  * Internet monitoring via pings to Google/Quad9/CloudFlare (collectd ping)
  * Packet loss monitoring via shell script, pinging Google 40 times
  * Speedtest monitoring via shell script -- (kind of broken, hit/miss, I'll explain below)
  * DNS Stats via AdguardHome Container in Docker
  * GeoIP Map for Destination (optional, provided by Netify logs, see Docker/netify-log.sh)
  * Device Traffic Panel via netify-log.sh (optional, provided by Netify logs). Src + Dst + Port + GeoInfo
  * Device Status (Hostname + IP + Status Online or Offline)
  * System Resources monitoring (CPU/MEM/Load/etc) via Prometheus on the Router
  * Monthly Bandwidth monitoring via vnStat2 (older months are kept)
  * WAN Speeds via Prometheus
  * Live traffic per device (nlbwmon -> collectd)
  * Traffic per client for the last 2 hours (nlbwmon -> collectd)
  * New Devices Connected to Network via hotplug script
  * collectd restarts by itself after an internet outage or WAN reconnect (collectd-wan-watch)
  * Destination IP / Port count and NAT Traffic (nat_traffic collector in Prometheus)
```

<br>

## Software Used to Monitor Traffic
### Home Server (Linux)
* A Linux Home Server running Docker + Docker Compose. `Docker/docker-compose.yml` has all the containers needed:
  * Prometheus - scrapes and stores the data
  * Grafana - displays the graphs (add Prometheus as the data source)
  * Loki + Promtail (optional, only with Netify) - collect and process Netify logs created by `netify-log.sh`
  * AdGuardHome (optional, `docker-compose-extras.yml`) - blocks Ads/etc.
  * collectd-exporter - receives collectd data from the router on **udp/25826** and exposes it to Prometheus
  * Adguard-exporter - collects data from AdGuardHome
  * `netify-log.sh` (optional, only with Netify) - opens a connection to netifyd on the router and writes a local JSON log

### Router (OpenWrt 24.10 / 25.12+)
* Custom shell scripts (in `/usr/bin`) that write report files to `/tmp/*.out`:
  * `1-hour-script.sh` - restarts Netify (does nothing useful without it)
  * `1-minute-script.sh` - WAN/public IP, vnStat monthly report, nlbwmon CSV, starts the internet outage monitor
  * `5-minute-script.sh` - not used at the moment
  * `12am-script.sh` - backs up vnstat.db, clears the new device file and the outage log
  * `15-second-script.sh` - client list (DHCP + ARP), also published at `http://<router-ip>/clientlist.html`
  * `device-status-ping.sh` - pings devices on the network to see if they are online
  * `new_device.sh` / `99-new-device` (hotplug) - detects new devices on the network
  * `packet-loss.sh` - pings Google 40 times a minute and records the packet loss
  * `speedtest.sh` - netperf speed test (if it doesn't run, the third-party server probably blocked your IP)
* `collectd-wan-watch` (service, script in `/usr/sbin`) - restarts collectd after an internet outage or a WAN reconnect
* Prometheus (`prometheus-node-exporter-lua`, port 9100) - CPU, memory, network, etc. plus the custom Lua collectors in `Router/lua`
* collectd (`luci-app-statistics`) - ping, interfaces, DHCP leases and per-device traffic, sent to the Home Server
* nlbwmon - per-device traffic accounting (works with nftables)
* vnStat2 - monthly WAN bandwidth usage
* Netifyd (optional, off by default) - deep-packet inspection agent that detects network protocols and applications. CPU-intensive

<br>

Taken screenshot from `OpenWRT-Dashboard-new-2026-11-18.json` using **OpenWRT 25.12.6** (apk).

![Grafana Dashboard](https://github.com/ryukora/Openwrt-Monitoring/blob/main/screenshots/dashboard-full-new_2026-11-19.png)
<!--![Grafana Dashboard](https://github.com/ryukora/Openwrt-Monitoring/blob/main/screenshots/dashboard-full-1.png) -->

<br>

## Which IP is which?

Two machines are involved. Don't mix them up, this is the most common mistake:

| Name | What it is | Example | Where you enter it |
|---|---|---|---|
| **Router IP** | The LAN IP of your OpenWrt router (the IP you open LuCI with) | `192.168.1.1` | `serverSetup.sh` |
| **Home Server IP** | The Linux machine that runs Docker (Prometheus, Grafana, collectd-exporter) | `192.168.1.10` | `routersetup.sh` |

If you enter the **router's own IP** as the Home Server IP, collectd sends its data back to the router and nothing shows up in Grafana. `routersetup.sh` now warns you when you do this.

<br>

## Home Server Installation (Linux)

* Download and run the server script:
  ```
  wget https://raw.githubusercontent.com/ryukora/Openwrt-Monitoring/main/serverSetup.sh
  chmod +x ./serverSetup.sh
  sudo ./serverSetup.sh
  ```
  * It asks for your **Router IP** and writes it into `Docker/prometheus.yml` and `Docker/netify-log.sh`
  * It asks if you want to install Docker; if it's already installed, that step is skipped
  * It asks if you want Netify (Enter = **No**, see [Netify is optional](#netify-is-optional)). Only with Yes it starts Loki + Promtail and creates the cron job `/etc/cron.d/netify-log-cronjob`
  * For `(Y/n)` questions, pressing **Enter** means **Yes**. For `(y/N)` questions, Enter means **No**

* Optional log cleanup cron jobs, only with Netify (`sudo crontab -e`):
  ```
  0 * * * * find /var/log/netify/ -name "netify.log*" -size +256M -delete
  0 0 * * * find /var/log/netify/ -type f -name "netify-cron.log*" -mtime +7 -exec rm -f {} \;
  ```
* Import `OpenWRT-Dashboard-new-2026-11-18.json` into Grafana.
  * The WAN panels use the device `eth0`. If your WAN port has another name, change it in those panels (list the names on the router with `ip link`).

<br>

## Router Installation (OpenWrt 24.10 with opkg, 25.12+ with apk)

The steps are the same for both versions. SSH into the router as root:

```
wget https://raw.githubusercontent.com/ryukora/Openwrt-Monitoring/main/routersetup.sh
chmod +x ./routersetup.sh
sh ./routersetup.sh
```

The script asks for the **Home Server IP** (see [Which IP is which?](#which-ip-is-which)).
At `Continue? (Y/n)` you can just press **Enter** (= Yes), and at `Install Netify? (y/N)` too (= No).

Non-interactive usage:
```
sh ./routersetup.sh 192.168.1.10        # Home Server IP as argument
sh ./routersetup.sh 192.168.1.10 -y     # no questions (Netify = No)
```

The LAN interface does not have to be called `lan`. The script asks the router which of its own addresses it uses to reach the Home Server (`ip route get <home-server-ip>`) and uses the interface that has that address (for example `vlan10_lan` on `br-lan.10`). It never picks an interface in the `wan` firewall zone. If detection fails, set the name yourself (list the names with `ubus list network.interface.*`):
```
LAN_INTERFACE=vlan10_lan sh ./routersetup.sh 192.168.1.10
```

The temperature / fan collector (`gl-router-temp.lua`, Grafana `router_temp` / `router_fan_speed`) is only for **GL.iNet** routers. The script installs it when it detects GL.iNet hardware (`/etc/glversion`, `gl_fan`, or "GL.iNet" in the board name) and skips it on everything else (x86, VMs, other brands). To force it on or off:
```
GL_TEMP=1 sh ./routersetup.sh 192.168.1.10    # install anyway
GL_TEMP=0 sh ./routersetup.sh 192.168.1.10    # skip / remove
```

### Netify is optional
netifyd inspects all traffic, which is CPU-intensive on the router, so it is **off by default**. Without it only four panels stay empty: GeoMap, Top Countries, Top Sites and Traffic. Everything else works.

```
NETIFY=1 sh ./routersetup.sh 192.168.1.10     # router: use Netify, don't ask
NETIFY=0 sh ./routersetup.sh 192.168.1.10     # router: don't use it, don't ask
sudo NETIFY=1 ./serverSetup.sh                # Home Server: same option
```

* If netifyd is already installed and you choose No, the script stops and disables it. To uninstall it: `apk del netifyd` (25.12+) or `opkg remove netifyd` (24.10).
* On the Home Server, Loki, its middleware and Promtail start only when `Docker/.env` contains `COMPOSE_PROFILES=netify`. `serverSetup.sh` writes that file. If you start the containers by hand and want Netify: `echo "COMPOSE_PROFILES=netify" > .env` in the `Docker` folder, then `docker compose up -d`.

### collectd-wan-watch
A small service that checks the internet every 15 seconds. It restarts collectd when the internet comes back after an outage (two failed checks in a row), or when the WAN IP changed (for example a quick PPPoE reconnect). It waits a random 30-300 seconds first and checks the connection again.

```
logread -e collectd-wan-watch                    # what it did
WAN_WATCH=0 sh ./routersetup.sh 192.168.1.10     # turn it off
```

You can run the script again at any time, for example to change the Home Server IP or to repair the configuration. It does not create duplicate cron jobs or duplicate collectd servers.

<pre>
routersetup.sh does the following:
* Detects OpenWrt version and package manager (apk on 25.12+, opkg on 24.10)
* Installs: curl, netperf, nlbwmon, vnstat2, openssh-sftp-server, netifyd (only if you want it),
  collectd + modules (rrdtool, network, ping, dhcpleases, lua, ...), luci-app-statistics,
  prometheus-node-exporter-lua + extra collectors
* Copies the custom scripts to /usr/bin and the Lua collectors to /usr/lib/lua/prometheus-collectors
  (gl-router-temp.lua only on GL.iNet devices, removed elsewhere)
* Installs nlbw2collectd (per-device traffic from nlbwmon into collectd)
* Adds the scripts to crontab
* Installs and starts the collectd-wan-watch service (WAN_WATCH=0 to skip)
* Detects the LAN interface (any name, e.g. lan, vlan10_lan) and sets the Prometheus exporter
  to listen on it (port 9100)
* Configures collectd with uci (no manual LuCI setup needed):
    - data interval 10 seconds
    - Network output -> Home Server IP, udp/25826
    - Ping 1.1.1.1, 8.8.8.8, 9.9.9.9
    - Interface traffic of the WAN device too (and the port below it, e.g. eth0 for PPPoE)
    - DHCP leases, RRDtool (LuCI graphs), include /etc/collectd/conf.d
    - Firewall (iptables) plugin disabled (not usable with nftables)
* Disables any enabled collectd plugin whose collectd-mod-* package is missing
  (otherwise collectd refuses to start)
* Tests the collectd configuration before restarting it
* Adds the WAN device to vnStat, sets nlbwmon refresh to 10s
* Raises the nlbwmon netlink buffer to 4 MB (/etc/sysctl.d/21-nlbwmon.conf)
* With Netify: sets netifyd to listen on the router LAN IP (for netify-log.sh), adds a [socket] section if missing.
  Without: stops and disables netifyd if it is installed
* Restarts the services and prints a validation summary
* Backs up changed configs as *.bak.&lt;date&gt;
</pre>

After the script, open **LuCI -> Statistics -> Graphs**. Graphs appear after about one minute. A reboot is recommended.

### Upgrading the router (24.10 -> 25.12)
A sysupgrade does not keep extra packages. After upgrading, just run `routersetup.sh` again. Your config files are kept, and the script installs the packages with `apk`.

<br>

## About the template (`Router/luci_statistics`)

Older versions of `routersetup.sh` asked two questions:

```
Enter Template Home Server IP currently used in configs:
Enter Home Server IP Address:
```

The "template IP" was the **example IP that was written in the config file** (the old template used `10.0.5.5`). The script searched for that IP and replaced it with your Home Server IP. But the script never copied the template to the router, so on a fresh router there was nothing to replace. That is why you got `[WARN] Home Server IP not found in luci_statistics` and collectd never sent anything.

**The new script does not need a template IP.** It writes the settings directly with `uci` and asks only for the Home Server IP.

`Router/luci_statistics` is still in the repo as a **reference**: it shows how `/etc/config/luci_statistics` looks after `routersetup.sh` on OpenWrt 24.10 / 25.12. It is built from the OpenWrt default config plus the changes made by the script.

| Setting in the template | Value | Why |
|---|---|---|
| `collectd.Interval` | `10` | 10-second data |
| `collectd.Include` | `/etc/collectd/conf.d` | loads `lua.conf` (nlbw2collectd) |
| `collectd_rrdtool.enable` | `1` | needed for LuCI -> Statistics -> Graphs |
| `collectd_network.enable` + `collectd_network_server.host` | `1` + `10.0.5.5` | **example** Home Server IP, port `25826` |
| `collectd_ping` | `1.1.1.1 8.8.8.8 9.9.9.9` | Internet Connection / Network Health panels |
| `collectd_interface.Interfaces` | `br-lan eth1` | LAN bridge + **example** WAN device, for the "(Kernel, WAN)" panels |
| `collectd_dhcpleases.enable` | `1` | DHCP leases count |
| `collectd_iptables.enable` | `0` | Firewall plugin, not usable with nftables |

You normally don't need it. If you want to use it by hand anyway:

```
cp /etc/config/luci_statistics /etc/config/luci_statistics.bak
wget -O /etc/config/luci_statistics https://raw.githubusercontent.com/ryukora/Openwrt-Monitoring/main/Router/luci_statistics
sed -i 's/10\.0\.5\.5/<YOUR-HOME-SERVER-IP>/' /etc/config/luci_statistics
/etc/init.d/luci_statistics restart
```

Make sure every plugin enabled in it has its package installed (`collectd-mod-ping`, `collectd-mod-dhcpleases`, `collectd-mod-lua`, ...), otherwise collectd does not start.

<br>

## Extra Configuration for OpenWrt

`routersetup.sh` now does all of this automatically. This section is only for checking or doing it by hand.

* **collectd** (LuCI -> Statistics -> Setup)
  * Collectd Settings: Data collection interval **10** seconds
  * Network plugins: **Ping** 1.1.1.1, 8.8.8.8, 9.9.9.9
  * Output plugins: **Network** -> Server interfaces -> your **Home Server IP**, port 25826 (see [screenshot](https://github.com/ryukora/Openwrt-Monitoring/blob/main/screenshots/Collectd-output.PNG))
  * Output plugins: **RRDTool** enabled (otherwise LuCI shows "No RRD data found")
  * **Do NOT configure the Firewall plugin** on OpenWrt 22.03+ (24.10, 25.12). It reads iptables rules, and fw4 uses nftables, so LuCI shows `TypeError: Cannot convert undefined or null to object` and there is nothing to monitor. The old screenshot `CollectD1-firewall.PNG` is for OpenWrt 21.02 only. Per-device traffic comes from nlbwmon now.

* **netifyd** (only with Netify, done by the script when the LAN interface is detected)
  * `netify-log.sh` on the Home Server connects to netifyd on the router, so netifyd must listen on the router's LAN IP:
    <pre>
    [socket]
    listen_address[0] = 192.168.1.1    &lt;--- your Router LAN IP
    listen_path[0] = /var/run/netifyd/netifyd.sock
    </pre>
  * `/etc/init.d/netifyd restart`

<br>

## Check that it works

On the router:
```
/etc/init.d/collectd status              # running
logread -e collectd                      # no "Could not find plugin" / "Parsing the config file failed"
ls /tmp/rrd/*/                           # one folder per plugin (ping, interface, nlbwmon, ...)
uci show luci_statistics | grep network_server   # host = Home Server IP
wget -qO- http://127.0.0.1:9100/metrics | head   # Prometheus exporter
```

On the Home Server:
```
curl -s http://localhost:9103/metrics | grep collectd_ping     # collectd data arrived
curl -s http://localhost:9103/metrics | grep collectd_nlbwmon  # per-device traffic arrived
```

<br>

## Troubleshooting

**`Continue? (Y/n)` -> pressed Enter -> "Setup cancelled."**
Fixed. Enter now means Yes for every `(Y/n)` question, in both scripts.

**`[WARN] Home Server IP not found in luci_statistics`**
From the old template-IP logic (see [About the template](#about-the-template-routerluci_statistics)). Download the new `routersetup.sh` and run it again.

**LuCI -> Statistics -> Graphs: "No RRD data found"**
collectd is not running or not writing RRD files. Usual causes:
* A plugin is enabled in LuCI but its `collectd-mod-*` package is not installed (for example the Firewall plugin without `collectd-mod-iptables`). collectd then stops with `Parsing the config file failed!` and procd keeps restarting it.
* `/etc/collectd/conf.d/collectd.conf` from an older version of this repo points to a Lua file that does not exist. The new script deletes it.
* RRDTool output plugin disabled.

Fix: revert any unsaved LuCI changes (top of the page: *UNSAVED CHANGES* -> Revert), then run `routersetup.sh` again. It repairs all of the above and tests the collectd config. Check with `logread -e collectd`.

**LuCI Firewall plugin: `TypeError: Cannot convert undefined or null to object`**
Expected on OpenWrt 22.03+ (nftables), both when you tick *Firewall* and when you click *Configure*. The LuCI page lists iptables rules (`iptables-save`), fw4 has none, and the page crashes on the empty list. This is a LuCI limitation, not a problem with this project. Leave the plugin disabled; per-device traffic comes from nlbwmon (`/tmp/rrd/*/nlbwmon-nlbwmon_rx` and `nlbwmon-nlbwmon_tx`).
If you enabled it with `uci`, turn it off again. Without `collectd-mod-iptables`, collectd will not start at all:
```
uci set luci_statistics.collectd_iptables.enable='0'
uci commit luci_statistics
/etc/init.d/luci_statistics restart
```

**`rrdtool plugin: rrd_update_r failed: ... .rrd: Not enough arguments`**
Harmless. In collectd 5.12 an RRD file can be put in the write queue twice when a flush happens at the same moment as a normal write (for example when collectd restarts after *Save & Apply* in LuCI). The first write stores the values, and the second one has nothing left to write, so rrdtool prints this. No data is lost.

**`rrd_update_r failed: ... opening '....rrd': No such file or directory`**
Harmless when it shows up once for a file. It happens the first time a new value appears (for example a DNS record type such as `dns_qtype-RRSIG` the first time it is seen) while the file is still being created. If the same file keeps failing every interval, stop collectd, remove the RRD data and start it again (graphs start from zero):
```
/etc/init.d/luci_statistics stop
rm -rf /tmp/rrd/*
/etc/init.d/luci_statistics start
```

All collectd messages are logged as `daemon.err` on OpenWrt (even "successfully loaded"), so the level alone does not mean something is wrong.

**`wget: Failed to send request: Operation not permitted` / `curl: (7) Failed to connect to <router-ip>:9100`**
Nothing listens on port 9100, so the Prometheus exporter is not running. See the next item.

**`Command failed: Not found` / `cat: can't open '/var/run/wrtbwmon.pid'` / `sh: you need to specify whom to kill` during setup**
From the old script restarting wrtbwmon (iptables-based, doesn't work on nftables). wrtbwmon is not installed by the new script anymore. To remove an old install on 24.10: `opkg remove luci-app-wrtbwmon wrtbwmon; rm -f /usr/sbin/wrtbwmon` (on 25.12 only `rm -f /usr/sbin/wrtbwmon` is needed).

**`udhcpc: started ... no lease, failing` during setup**
Harmless. dnsmasq checks at restart whether another DHCP server exists on the LAN. "no lease" means there is none, which is good.

**`nlbwmon: Netlink receive failure: Out of memory` / `Unable to dump conntrack: No buffer space available`**
Not the router's RAM. nlbwmon receives connection data from the kernel through a buffer, and when that buffer is full, some traffic is not counted. nlbwmon asks for 512 KB, but the kernel limit `net.core.rmem_max` is lower by default. The new `routersetup.sh` raises both to 4 MB. By hand:
```
echo "net.core.rmem_max=4194304" > /etc/sysctl.d/21-nlbwmon.conf
sysctl -w net.core.rmem_max=4194304
uci set nlbwmon.@nlbwmon[0].netlink_buffer_size='4194304'
uci commit nlbwmon
/etc/init.d/nlbwmon restart
```
If it still shows up on a very busy network, use `8388608` in all three places. The script keeps a bigger value if you set one.

**Per-device traffic panels are empty**
* `logread -e nlbw` and `nlbw -c json -g ip` on the router must show data
* Only devices in the DHCP leases / static DHCP hosts are reported
* The panels use `collectd_nlbwmon_ipt_bytes_total`. Re-import the dashboard JSON from this repo if you still have the old iptmon queries (`collectd_iptables_ipt_bytes_total`)

**`[WARN] Prometheus exporter is NOT running` / `Router LAN IP : unknown`**
The LAN interface was not found (older script versions assumed it is called `lan`). The exporter's `listen_interface` must be an existing **logical** interface name from `/etc/config/network`, otherwise it never starts (`logread -e prometheus` shows "defering start until listen interface ... becomes ready"). Run the new `routersetup.sh` again, or set it yourself:
```
ubus list network.interface.*          # e.g. network.interface.vlan10_lan
LAN_INTERFACE=vlan10_lan sh ./routersetup.sh <home-server-ip>
```

**Prometheus has no router data**
`uci get prometheus-node-exporter-lua.main.listen_interface` must be your LAN interface, `wget -qO- http://<router-ip>:9100/metrics` must work, and the Router IP in `Docker/prometheus.yml` must be correct.

<br>

--------

Credit: I used Matthew Helmke's blog and Grafana dashboard, adding some updates. I can't say I'm an expert in Grafana or Prometheus (first time using Prom) https://grafana.com/blog/2021/02/09/how-i-monitor-my-openwrt-router-with-grafana-cloud-and-prometheus/
