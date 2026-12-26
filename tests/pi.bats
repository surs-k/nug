#!/usr/bin/env bats
	# Ai - the Pi's card: what pi.sh accepts, how it fills in the setup, and
	#      the wake command's packet; no card is touched, no network used
	#      every key and address here is made up on the spot

bats_require_minimum_version 1.5.0

setup() {
	HERE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	# shellcheck source=../scripts/pi.sh
	source "$HERE/scripts/pi.sh"
		# Ai - the script's own strictness, undone; -e stays, bats needs it to
		#      notice a failed line that is not the last
	set +u +o pipefail
	ssh-keygen -q -t ed25519 -N '' -C 'someone@somewhere' -f "$BATS_TEST_TMPDIR/a"
	ssh-keygen -q -t ed25519 -N '' -C 'someone@laptop' -f "$BATS_TEST_TMPDIR/b"
	PAIRS=(02 00 5e 10 0a ff)
	CARD="$(IFS=:; printf '%s' "${PAIRS[*]}")"
}

	# Ai - a value out of a filled-in file, as a real YAML reader sees it
yaml_get() { python3 -c 'import sys, yaml; d = yaml.safe_load(open(sys.argv[1])); print(eval(sys.argv[2], {}, {"d": d}), end="")' "$1" "$2"; }

fill_all() {
	local f
	set_values "$@"
	for f in user-data network-config meta-data; do
		fill "$HERE/pi/$f" > "$BATS_TEST_TMPDIR/$f" || return 1
	done
}


#    What is accepted


@test "a card address is taken in capitals, with dashes and with spaces around it" {
	run mac_clean "  $(tr 'a-f:' 'A-F-' <<< "$CARD") "
	[ "$status" -eq 0 ]
	[ "$output" = "$CARD" ]
}

@test "a wrong card address is refused" {
	local bad
	for bad in "" "${CARD%:*}" "$CARD:01" "${CARD/02/0g}" "${CARD//:/}" "$(tr '[:xdigit:]' 0 <<< "$CARD")" "$(tr '[:xdigit:]' f <<< "$CARD")" "01${CARD:2}"; do
		run mac_clean "$bad"
		[ "$status" -ne 0 ]
		[ -z "$output" ]
	done
}

@test "a public key loses its comment" {
	run pub_clean "$BATS_TEST_TMPDIR/a.pub"
	[ "$status" -eq 0 ]
	[ "$output" = "$(cut -d' ' -f1,2 "$BATS_TEST_TMPDIR/a.pub")" ]
}

@test "a private key, two keys, a broken key or no file is refused" {
	cat "$BATS_TEST_TMPDIR/a.pub" "$BATS_TEST_TMPDIR/b.pub" > "$BATS_TEST_TMPDIR/two"
	printf 'ssh-ed25519 AAAA\n' > "$BATS_TEST_TMPDIR/broken"
	sed 's/^/command="x" /' "$BATS_TEST_TMPDIR/a.pub" > "$BATS_TEST_TMPDIR/options"
	local bad
	for bad in a two broken options nothing; do
		run pub_clean "$BATS_TEST_TMPDIR/$bad"
		[ "$status" -ne 0 ]
		[ -z "$output" ]
	done
}

@test "Wi-Fi names and passwords have their right lengths" {
	wifi_name_ok 'Home: "2.4" #1'
	run ! wifi_name_ok ''
	run ! wifi_name_ok "$(printf 'x%.0s' {1..33})"
	run ! wifi_name_ok $'two\nlines'
	wifi_password_ok 'a: b"c\d#e'
	run ! wifi_password_ok 'seven77'
	run ! wifi_password_ok "$(printf 'x%.0s' {1..64})"
	run ! wifi_password_ok $'tab\tinside'
}

@test "countries and time zones are real ones, and one gives the other" {
	country_ok GB
	run ! country_ok XQ
	run ! country_ok gb
	zone_ok Europe/London
	run ! zone_ok ../../etc/passwd
	run ! zone_ok Europe/Nowhere
	run zone_country Europe/Paris
	[ "$output" = FR ]
}

@test "only a real wired card with a cable in is offered" {
	NET="$BATS_TEST_TMPDIR/net"
	mkdir -p "$NET"/{eth0/device,eth1/device,wlan0/device,wlan0/wireless,vpn0}
	printf '1\n' | tee "$NET"/{eth0,eth1,wlan0,vpn0}/{type,carrier} > /dev/null
	printf '0\n' > "$NET/eth1/carrier"
	run wired_cards
	[ "$output" = eth0 ]
}


#    Filling in


@test "every name in the templates is filled in, and the files are real YAML" {
	# shellcheck disable=SC2016  # the $ is part of the password
	local pass='te$t: "a\b" #@KEYS@ & more'
	fill_all 'Home: "2.4" #1' "$pass" GB Europe/London "$CARD" "$(pub_clean "$BATS_TEST_TMPDIR/a.pub")" ''
	run ! grep -E '@(WAKE|SETUP|FIREWALL|TAILSCALE_KEY|TIMEZONE|PC_CARD|COUNTRY|CARD_ID|WIFI_NAME|WIFI_PASSWORD)@' "$BATS_TEST_TMPDIR"/{user-data,network-config,meta-data}
	[ "$(head -n1 "$BATS_TEST_TMPDIR/user-data")" = '#cloud-config' ]
	[ "$(yaml_get "$BATS_TEST_TMPDIR/network-config" 'list(d["network"]["wifis"]["wlan0"]["access-points"])[0]')" = 'Home: "2.4" #1' ]
	[ "$(yaml_get "$BATS_TEST_TMPDIR/network-config" 'list(d["network"]["wifis"]["wlan0"]["access-points"].values())[0]["password"]')" = "$pass" ]
	[ "$(yaml_get "$BATS_TEST_TMPDIR/user-data" '[f["content"] for f in d["write_files"] if f["path"] == "/etc/wake.conf"][0]')" = "$CARD" ]
	[ "$(yaml_get "$BATS_TEST_TMPDIR/user-data" 'len(d["user"]["ssh_authorized_keys"])')" = 1 ]
}

@test "the wake command, the setup and the firewall arrive as they are here" {
	fill_all Home password1 GB Europe/London "$CARD" "$(pub_clean "$BATS_TEST_TMPDIR/a.pub")" ''
	local pair
	for pair in /usr/local/bin/wake=wake /usr/local/sbin/pi-setup=setup /etc/nftables.conf=nftables.conf; do
		yaml_get "$BATS_TEST_TMPDIR/user-data" "[f['content'] for f in d['write_files'] if f['path'] == '${pair%=*}'][0]" \
			| base64 -d | cmp - "$HERE/pi/${pair#*=}"
	done
}

@test "the laptop's key can only run wake" {
	fill_all Home password1 GB Europe/London "$CARD" "$(pub_clean "$BATS_TEST_TMPDIR/a.pub")" "$(pub_clean "$BATS_TEST_TMPDIR/b.pub")"
	[ "$(yaml_get "$BATS_TEST_TMPDIR/user-data" 'd["user"]["ssh_authorized_keys"][0]')" = "$(pub_clean "$BATS_TEST_TMPDIR/a.pub")" ]
	[ "$(yaml_get "$BATS_TEST_TMPDIR/user-data" 'd["user"]["ssh_authorized_keys"][1]')" = "restrict,from=\"100.64.0.0/10,fd7a:115c:a1e0::/48\",command=\"/usr/local/bin/wake\" $(pub_clean "$BATS_TEST_TMPDIR/b.pub")" ]
}

@test "a name without a value stops the filling in" {
	printf 'a: @NOBODY@\n' > "$BATS_TEST_TMPDIR/t"
	run fill "$BATS_TEST_TMPDIR/t"
	[ "$status" -ne 0 ]
}

@test "the templates in the repo hold no answers" {
	run grep -E '^ *(timezone|content: @PC|ssh_authorized_keys|password|regulatory-domain|instance-id)' "$HERE"/pi/{user-data,network-config,meta-data} -h
	[ "${#lines[@]}" -eq 6 ]
	local l
	for l in "${lines[@]}"; do [[ "$l" =~ :\ @[A-Z_]+@$ ]]; done
}


#    Card


@test "a card Imager has set up already, or no card at all, is refused" {
	local at="$BATS_TEST_TMPDIR/bootfs"
	mkdir "$at"
	run card_ok "$at"
	[ "$status" -ne 0 ]
	touch "$at"/{cmdline.txt,config.txt,user-data,network-config,meta-data}
	card_ok "$at"
	printf 'root=x ds=nocloud;i=y\n' > "$at/cmdline.txt"
	run card_ok "$at"
	[ "$status" -ne 0 ]
}

@test "a card with the 64-bit system is refused, since a Zero W can't start it" {
	local at="$BATS_TEST_TMPDIR/bootfs"
	mkdir "$at"
	touch "$at"/{cmdline.txt,config.txt,user-data,network-config,meta-data,kernel8.img}
	run card_ok "$at"
	[ "$status" -ne 0 ]
	[[ "$output" == *"32-bit"* ]]
		# the 32-bit one brings the kernels of all of them
	touch "$at"/{kernel.img,kernel7.img}
	card_ok "$at"
}

@test "the Pi takes the updates of the 32-bit and of the 64-bit system" {
	local from
	fill_all Home password1 GB Europe/London "$CARD" "$(pub_clean "$BATS_TEST_TMPDIR/a.pub")" ''
	from="$(yaml_get "$BATS_TEST_TMPDIR/user-data" '[f["content"] for f in d["write_files"] if f["path"].endswith("52pi-updates")][0]')"
	[[ "$from" == *"origin=Raspbian,"* && "$from" == *"origin=Debian,"* && "$from" == *"origin=Tailscale,"* ]]
}


	# Ai - a home of its own, a card, a PC that answers over ssh, and a network
	#      card in the machine itself, which is another one than the PC's
card_here() {
	H="$BATS_TEST_TMPDIR/home"; AT="$BATS_TEST_TMPDIR/bootfs"; BIN="$BATS_TEST_TMPDIR/bin"
	mkdir -p "$H/.config/rebuild" "$AT" "$BIN" "$BATS_TEST_TMPDIR/net/eth0/device"
	touch "$AT"/{cmdline.txt,config.txt,user-data,network-config,meta-data}
	printf '1\n' | tee "$BATS_TEST_TMPDIR"/net/eth0/{type,carrier} > /dev/null
	printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/net/eth0/address"
	printf 'MACHINE=%s\n' "$2" > "$H/.install-config"
	printf '#!/bin/sh\necho Europe/London\n' > "$BIN/timedatectl"
	printf '#!/bin/sh\necho "$*" > "%s/asked"\ncat "%s/told"\n' "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" > "$BIN/ssh"
	chmod +x "$BIN"/*
}
pi_sh() { env -u XDG_CONFIG_HOME HOME="$H" PATH="$BIN:$PATH" NET="$BATS_TEST_TMPDIR/net" bash "$HERE/scripts/pi.sh" "$@"; }

@test "a card written on the laptop: the PC's key may do all, the laptop's only wake, and the Pi wakes the PC" {
	card_here "$(IFS=:; printf '%s' 02 00 5e 20 0b 01 | sed 's/../&:/g; s/:$//')" laptop
	{ printf '%s\n' "$CARD"; pub_clean "$BATS_TEST_TMPDIR/a.pub"; } > "$BATS_TEST_TMPDIR/told"
		# before "pc setup" there is nobody to ask, and nothing is written
	run pi_sh write "$AT" < /dev/null
	[ "$status" -ne 0 ]
	[[ "$output" == *"pc setup"* ]]
	[ ! -s "$AT/user-data" ]

	touch "$H/.config/rebuild/pc.ssh"
	cp "$BATS_TEST_TMPDIR/b.pub" "$H/.config/rebuild/key.pub"
	run pi_sh write "$AT" < <(printf 'Home\npassword1\npassword1\n\n')
	[ "$status" -eq 0 ]
	[[ "$output" != *"$CARD"* && "$output" != *password1* ]]
	grep -q 'pc.ssh pc bash ~/rebuild/scripts/pi.sh pc' "$BATS_TEST_TMPDIR/asked"
	[ "$(yaml_get "$AT/user-data" '[f["content"] for f in d["write_files"] if f["path"] == "/etc/wake.conf"][0]')" = "$CARD" ]
	[ "$(yaml_get "$AT/user-data" 'len(d["user"]["ssh_authorized_keys"])')" = 2 ]
	[ "$(yaml_get "$AT/user-data" 'd["user"]["ssh_authorized_keys"][0]')" = "$(pub_clean "$BATS_TEST_TMPDIR/a.pub")" ]
	local wakes
	wakes="$(yaml_get "$AT/user-data" 'd["user"]["ssh_authorized_keys"][1]')"
	[[ "$wakes" == restrict,* && "$wakes" == *"$(pub_clean "$BATS_TEST_TMPDIR/b.pub")" ]]
		# and the laptop made itself no key that nobody asked for
	[ ! -e "$H/.ssh" ]
}

@test "on the laptop, a PC that tells something else leaves the card as it was" {
	card_here 02 laptop
	touch "$H/.config/rebuild/pc.ssh"
	cp "$BATS_TEST_TMPDIR/b.pub" "$H/.config/rebuild/key.pub"
	local told
	for told in '' "$CARD" "nonsense"$'\n'"$(pub_clean "$BATS_TEST_TMPDIR/a.pub")" "$CARD"$'\n'"$(pub_clean "$BATS_TEST_TMPDIR/b.pub")"; do
		printf '%s\n' "$told" > "$BATS_TEST_TMPDIR/told"
		run pi_sh write "$AT" < <(printf 'Home\npassword1\npassword1\n\n')
		[ "$status" -ne 0 ]
		[ ! -s "$AT/user-data" ]
	done
}

@test "the PC tells the laptop its network card and a key it makes if it has none" {
	card_here "$CARD" pc
	run --separate-stderr pi_sh pc
	[ "$status" -eq 0 ]
	[ "${#lines[@]}" -eq 2 ]
	[ "${lines[0]}" = "$CARD" ]
	[ "${lines[1]}" = "$(pub_clean "$H/.ssh/id_ed25519.pub")" ]
	run --separate-stderr pi_sh pc
	[ "${lines[1]}" = "$(pub_clean "$H/.ssh/id_ed25519.pub")" ]
		# two cables: which one is the PC's own is not guessed
	cp -R "$BATS_TEST_TMPDIR/net/eth0" "$BATS_TEST_TMPDIR/net/eth1"
	run pi_sh pc
	[ "$status" -ne 0 ]
		# and a laptop never says it is the PC
	rm -r "$BATS_TEST_TMPDIR/net/eth1"
	printf 'MACHINE=laptop\n' > "$H/.install-config"
	run pi_sh pc
	[ "$status" -ne 0 ]
}


#    Wake


	# Ai - loads the command without running it
wake_py() {
	python3 -B -c '
import sys, types, ipaddress
w = types.ModuleType("wake")
exec(compile(open(sys.argv[1]).read(), "wake", "exec"), w.__dict__)
sys.stdout.write(str(eval(sys.argv[2], {"w": w, "ipaddress": ipaddress, "arg": sys.argv[3:]})))' "$HERE/pi/wake" "$@"
}

@test "the magic packet is six ff bytes and the address sixteen times" {
	local want
	want="ffffffffffff$(printf "${CARD//:/}%.0s" {1..16})"
	run wake_py 'w.packet(w.card(arg[0])).hex()' "$CARD"
	[ "$output" = "$want" ]
	[ "${#output}" -eq 204 ]
}

@test "wake refuses a wrong address" {
	run ! wake_py 'w.card(arg[0])' "${CARD%:*}"
}

@test "a home network is asked whole, a very large one only nearby" {
	local net=10.0.5.7
	run wake_py 'len(w.neighbours(ipaddress.ip_interface(arg[0])))' "$net/24"
	[ "$output" = 253 ]
	run wake_py 'len(w.neighbours(ipaddress.ip_interface(arg[0])))' "$net/8"
	[ "$output" = 253 ]
}

	# Ai - wake's own main, on this computer instead of a home: the PC answers
	#      or not, and its two doors are ports that say one word and hang up
wake_here() {   # the word asked for, then: on, pin or gone
	WORD="$1" HOW="$2" timeout 20 python3 -B - "$HERE/pi/wake" <<- 'PY'
	import io, ipaddress, os, socket, sys, threading, types
	w = types.ModuleType("wake")
	exec(compile(open(sys.argv[1]).read(), "wake", "exec"), w.__dict__)
	how, sys.argv = os.environ["HOW"], ["wake"]
	os.environ["SSH_ORIGINAL_COMMAND"] = os.environ["WORD"]
	def door(word):
	    s = socket.create_server(("localhost", 0))
	    def serve():
	        while True:
	            c, _ = s.accept()
	            # wake may hang up first; an error here while Python ends would end it badly
	            try: c.sendall(word); c.shutdown(socket.SHUT_WR); c.recv(10)
	            except OSError: pass
	            c.close()
	    threading.Thread(target=serve, daemon=True).start()
	    return s.getsockname()[1]
	shut = socket.create_server(("localhost", 0)); gone = shut.getsockname()[1]; shut.close()
	w.PORTS = {"door": door(b"PIN?") if how == "pin" else gone, "ssh": door(b"SSH!")}
	w.home = lambda: ("lo", ipaddress.ip_interface("127.0.0.1/8"))
	w.open = lambda p, *a, **k: io.StringIO("02:00:5e:10:0a:01")
	w.look = lambda *a: None if how == "gone" else "localhost"
	w.WAIT = 0.1
	w.time.sleep = lambda s: None
	w.main()
	PY
}

@test "wake says in its ending whether the PC is on, at its PIN, or silent" {
	run wake_here "" on
	[ "$status" -eq 0 ]
	run wake_here wake pin
	[ "$status" -eq 3 ]
	[[ "$output" == *"waits for its PIN"* ]]
	run wake_here wake gone
	[ "$status" -eq 1 ]
}

@test "the laptop's key is led to the PC's two doors, and nowhere else" {
	run wake_here door pin
	[ "$output" = "PIN?" ]
	run wake_here ssh on
	[ "$output" = "SSH!" ]
	run wake_here door on
	[ "$status" -ne 0 ]
	local bad
	for bad in "sh" "wake; id" "door 22" "ssh -v" "/usr/bin/id"; do
		run wake_here "$bad" on
		[ "$status" -ne 0 ]
		[[ "$output" == *"can only wake the PC"* ]]
	done
}
