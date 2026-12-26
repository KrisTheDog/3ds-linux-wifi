# Shared helpers for the wifi-* commands (sourced)

L=/mnt/sd/linux
CONF=$L/wpa_supplicant.conf
RUNCONF=/run/wpa_supplicant.conf
CTRL=/run/wpa_supplicant
WPALOG=/var/log/wpa_supplicant.log
DHCPLOG=/var/log/udhcpc.log
SCANLIST=/run/wifi-scan.list

wpa() { wpa_cli -p $CTRL -i wlan0 "$@" 2>/dev/null; }

have_wlan() {
	[ -d /sys/class/net/wlan0 ] && return 0
	echo "Wi-Fi: no wlan0 interface (firmware not loaded?) - see: wifi-debug"
	return 1
}

wpa_running() { [ -S $CTRL/wlan0 ] && wpa ping | grep -q PONG; }

wpa_state() { wpa status | sed -n 's/^wpa_state=//p'; }

ipv4() { ip -4 addr show dev wlan0 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p' | head -n1; }

# Start wpa_supplicant (killing any old one) with config file $1
# (WEXT is the interface verified on hardware; nl80211 is the fallback)
start_wpa() {
	killall udhcpc wpa_supplicant 2>/dev/null
	for i in 1 2 3 4 5 6 7 8 9 10; do
		pidof wpa_supplicant >/dev/null || break
		sleep 0.2
	done
	rm -f $CTRL/wlan0
	mkdir -p $CTRL
	ip link set wlan0 up
	: > $WPALOG
	wpa_supplicant -B -i wlan0 -D wext,nl80211 -c "$1" -P /run/wpa_supplicant.pid \
		-t -f $WPALOG $WPA_DEBUG > /run/wpa_start.err 2>&1
	for i in $(seq 25); do
		wpa_running && return 0
		sleep 0.2
	done
	# Show why it did not come up
	echo "wpa_supplicant did not start:"
	cat /run/wpa_start.err $WPALOG 2>/dev/null | grep -v '^$' | tail -n 6 | cut -c1-78 | sed 's/^/  /'
	return 1
}

# Bytes of $1 as lowercase hex (for ssid=<hex> in the config)
tohex() { printf '%s' "$1" | hexdump -ve '1/1 "%02x"'; }

# wpa_cli prints SSIDs escaped: printable ASCII as-is, \\ and \" for
# backslash/quote, \xNN for every other byte. Convert that text to hex.
esc_ssid_to_hex() {
	printf '%s\n' "$1" | awk '
	BEGIN { for (i = 32; i < 127; i++) ord[sprintf("%c", i)] = i }
	{
		s = $0; out = ""; i = 1; n = length(s)
		while (i <= n) {
			c = substr(s, i, 1)
			if (c == "\\" && i < n) {
				d = substr(s, i + 1, 1)
				if (d == "x") { out = out tolower(substr(s, i + 2, 2)); i += 4; continue }
				out = out sprintf("%02x", ord[d]); i += 2; continue
			}
			out = out sprintf("%02x", ord[c]); i++
		}
		print out
	}'
}
