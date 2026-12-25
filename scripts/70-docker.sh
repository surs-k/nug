#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 30-security

if [[ "${WANT_DOCKER:-yes}" != yes ]]; then
	note "self hosting turned off in $CONFIG"
	stage_done
	exit 0
fi

STACKS_SRC="$REPO/stacks"
STACKS_DIR="/srv/rebuild/stacks"

WANT="${WANT_STACKS:-searxng}"

	# Ai - accept the shorthand even if it reached the config by hand
case "$WANT" in
	all|ALL)   WANT="searxng,odysseus,portainer,invidious,comfyui,jellyfin" ;;
	none|NONE) WANT="" ;;
esac

	# Ai - Odysseus searches the web through private search, and search sets
	#      up the selfhost account both run under, so Odysseus brings search
if contains "$WANT" "odysseus" && ! contains "$WANT" "searxng"; then
	WANT="searxng,$WANT"
fi

note "services: ${WANT:-none}"

	# Ai - Docker runs as root, so it is only the fallback now, your call
	#      10 December: it comes in only for a service that has no rootless
	#      setup yet; search, Odysseus and ComfyUI have one
NEED_DOCKER=no
for s in portainer invidious jellyfin; do
	contains "$WANT" "$s" && NEED_DOCKER=yes
done



#    Search


section "Search"

	# Ai - private search runs rootless, under an account of its own called
	#      selfhost, your call 10 December; nobody logs in to that account,
	#      and a service that breaks out lands in it, not in yours or root's
	#      it runs only while you use it: systemd listens on 127.0.0.1:8080, the
	#      first visit starts search, and 15 minutes without a visit stops it
	#      once a day it is woken, Podman updates it, puts the old version back
	#      if the new one won't come up healthy, and it goes back to sleep
	#      the cache helper valkey is gone: search's own settings leave it off,
	#      and only a public search needs it

SVC=selfhost
SVC_HOME=/var/lib/selfhost
SX_DIR="$SVC_HOME/searxng"
SX_IMAGE=ghcr.io/searxng/searxng:latest

	# Ai - selfhost's own commands, run from a folder it may read
	#      SVC_RUN is a plain command, not a function, so the time limits can
	#      run it too; it is filled in once the account exists
SVC_RUN=()
as_svc()  { "${SVC_RUN[@]}" "$@"; }

	# Ai - a download, tried once by Podman itself: Podman's own 3 tries
	#      inside the time limit's 3 made 9 for each image, about 30 s each
	#      when nothing answers; the time limit's tries, with their waits,
	#      are the chance a real hiccup gets, and Podman keeps the layers it
	#      already has for the next try
PULL=(podman pull --retry 0)
svc_ctl() { as_svc systemctl --user "$@"; }

	# Ai - a doorbell restarts only with nobody inside: while a service is
	#      in use, its proxy holds the doorbell and systemd refuses ("Socket
	#      service searxng-proxy.service already active, refusing", the VM's
	#      rebuild on 15 December, with Odysseus using search); the proxy is
	#      stopped first, which only drops that one link, the service itself
	#      keeps running
door_again() { svc_ctl stop "$1-proxy.service" && svc_ctl restart "$1-proxy.socket"; }

	# Ai - is the doorbell up, without ringing it
sx_listening() { contains "$(capture ss -Hltn 'sport = :8080')" '127.0.0.1:8080'; }

	# Ai - ringing it: this starts search, and it stops again when unused
sx_opens() { curl -fsS -o /dev/null --max-time 180 http://127.0.0.1:8080/healthz; }

svc_bus() { $SUDO test -S "/run/user/$SVC_UID/bus"; }

	# Ai - @services, mounted where the account lives; what an earlier install
	#      kept there on the system disk moves over, without the images, which
	#      are downloaded again; the old folder goes only when both are equal
svc_area() {
	local top=/mnt/data-root/@services uuid old
	mountpoint -q "$SVC_HOME" && return 0
	mountpoint -q /mnt/data-root || { note "no data disk, the services' data stays on the system disk"; return 0; }

	$SUDO test -d "$top" || run "an area for the services' data" $SUDO btrfs subvolume create "$top"

	if $SUDO test -d "$SVC_HOME" && [[ -n "$($SUDO ls -A "$SVC_HOME")" ]] && [[ -z "$($SUDO ls -A "$top")" ]]; then
		old="$(id -u "$SVC" 2> /dev/null || true)"
		if [[ -n "$old" ]]; then
			$SUDO loginctl disable-linger "$SVC" || true
			$SUDO systemctl stop "user@$old.service" || true
		fi
		pac rsync
		run "move the services' data to the data disk" $SUDO rsync -aHAX --numeric-ids \
			--exclude=/.local/share/containers "$SVC_HOME/" "$top/"
		if [[ -n "$($SUDO rsync -aHAXnci --numeric-ids --exclude=/.local/share/containers "$SVC_HOME/" "$top/")" ]]; then
			flag "the services' data did not move whole, it stays on the system disk"
			return 1
		fi
		$SUDO btrfs subvolume delete "$SVC_HOME/.local/share/containers" > /dev/null 2>&1 || true
		$SUDO find "$SVC_HOME" -mindepth 1 -delete
	fi

	uuid="$($SUDO blkid -s UUID -o value /dev/mapper/cryptdata)"
	[[ -n "$uuid" ]] || { printf 'no cryptdata UUID\n' >&2; return 1; }
	awk -v at="$SVC_HOME" '$2 == at { f = 1 } END { exit !f }' /etc/fstab \
		|| printf 'UUID=%s %s btrfs subvol=/@services,noatime,compress=zstd:1 0 0\n' "$uuid" "$SVC_HOME" \
			| $SUDO tee -a /etc/fstab > /dev/null
	$SUDO mkdir -p "$SVC_HOME"
	run "reload systemd" $SUDO systemctl daemon-reload
	run "mount the services' area" $SUDO mount "$SVC_HOME"
	run "copy it every night too" write_btrbk_conf
}

	# Ai - after a reinstall the account can get other numbers than the ones
	#      on the kept files, its own and the range its containers use; the
	#      files get today's numbers then, and the images, which carry the old
	#      ones inside, are downloaded again
svc_owns() {
	local sub was
	sub="$(awk -F: -v u="$SVC" '$1 == u { print $2; exit }' /etc/subuid)"
	[[ -n "$sub" ]] || return 0
	was="$($SUDO cat "$SVC_HOME/.rebuild-ids" 2> /dev/null || true)"
	[[ "$was" == "$SVC_UID $(id -g "$SVC") $sub" ]] && return 0
	if [[ "$was" =~ ^[0-9]+\ [0-9]+\ [0-9]+$ ]]; then
		$SUDO btrfs subvolume delete "$SVC_HOME/.local/share/containers" > /dev/null 2>&1 \
			|| $SUDO rm -rf "${SVC_HOME:?}/.local/share/containers"
			# shellcheck disable=SC2086  # three numbers, three words
		run "give the kept data to today's account" $SUDO python3 -I "$REPO/scripts/renumber.py" \
			"$SVC_HOME" $was "$SVC_UID" "$(id -g "$SVC")" "$sub"
	else
		$SUDO chown "$SVC:$SVC" "$SVC_HOME"
	fi
	$SUDO chmod 700 "$SVC_HOME"
	printf '%s %s %s\n' "$SVC_UID" "$(id -g "$SVC")" "$sub" | $SUDO tee "$SVC_HOME/.rebuild-ids" > /dev/null
}

if contains "$WANT" "searxng"; then


## Account

	pac podman crun

		# Ai - what the services keep has an area of its own on the data disk:
		#      a reinstall that keeps your files keeps your chats, going back to
		#      an older system leaves them alone, and the nightly copy takes them
	svc_area

	if id -u "$SVC" &> /dev/null; then
		note "the $SVC account already exists"
	else
			# Ai - a system account, so it never shows on the login screen;
			#      its own range of user numbers lets containers run as
			#      their own users inside it
		run "make the $SVC account" $SUDO useradd --system --add-subids-for-system \
			--create-home --home-dir "$SVC_HOME" --shell /usr/bin/nologin \
			--comment "self hosted services" "$SVC"
	fi

	SVC_UID="$(id -u "$SVC")"
		# Ai - with the watcher already here, the first visit to search came to
		#      a question nobody answered, and was refused (seen in the VM on
		#      24 December, an existing machine that got search again)
	if pacman -Qq opensnitch &> /dev/null; then
		os_allow_hosted
		os_settle
	fi
	svc_owns
	SVC_RUN=(runuser -u "$SVC" -- env -C / HOME="$SVC_HOME" XDG_RUNTIME_DIR="/run/user/$SVC_UID")
	[[ -n "$SUDO" ]] && SVC_RUN=("$SUDO" "${SVC_RUN[@]}")

		# Ai - images change daily, so they live in a subvolume of their own,
		#      which keeps them out of the system's rewind points
	SVC_STORE="$SVC_HOME/.local/share/containers"
	$SUDO install -d -o "$SVC" -g "$SVC" -m 700 "$SVC_HOME/.local" "$SVC_HOME/.local/share"
		# Ai - selfhost's folder is closed to you, so it is looked at as root
	if ! $SUDO test -e "$SVC_STORE" && [[ "$($SUDO stat -f -c %T "$SVC_HOME")" == btrfs ]]; then
		run "keep images out of rewind points" $SUDO btrfs subvolume create "$SVC_STORE"
		$SUDO chown "$SVC:$SVC" "$SVC_STORE"
		$SUDO chmod 700 "$SVC_STORE"
	fi

		# Ai - linger starts selfhost's own systemd at power-on, so the doorbell
		#      listens with nobody logged in; search itself does not start
	run "selfhost's systemd at power-on" $SUDO loginctl enable-linger "$SVC"
	wait_for 30 svc_bus || flag "selfhost's systemd did not start"


## Search

		# Ai - the Docker copy of search, from before, would fight the doorbell
		#      for port 8080; its containers go, its settings stay in /srv
	if command -v docker &> /dev/null && $SUDO docker info &> /dev/null; then
		OLD="$(capture $SUDO docker ps -a --format '{{.Names}}')"
		for c in searxng searxng-valkey; do
			[[ $'\n'"$OLD"$'\n' == *$'\n'"$c"$'\n'* ]] || continue
			soft "remove docker's old $c" $SUDO docker rm -f "$c"
		done
	fi
	$SUDO rm -f "$STACKS_DIR/searxng/compose.yaml" "$STACKS_DIR/searxng/tailnet.yaml"

	$SUDO install -d -o "$SVC" -g "$SVC" -m 700 "$SX_DIR"
	$SUDO install -d -o "$SVC" -g "$SVC" -m 755 "$SX_DIR/config" "$SX_DIR/data"

	if $SUDO test -s "$SX_DIR/env"; then
		note "search's secret already set"
	else
		printf 'SEARXNG_SECRET=%s\n' "$(openssl rand -hex 32)" \
			| $SUDO install -o "$SVC" -g "$SVC" -m 600 /dev/stdin "$SX_DIR/env"
	fi

		# Ai - the tailnet address is added to the doorbell when there is one;
		#      FreeBind lets it listen before Tailscale is up
	SX_TAILNET=""
	if TS_IP="$(tailnet_ip)"; then
		SX_TAILNET="ListenStream=$TS_IP:8080
FreeBind=true"
		note "search will also answer on $TS_IP"
	fi

	QD="$SVC_HOME/.config/containers/systemd"
	UD="$SVC_HOME/.config/systemd/user"
	$SUDO install -d -o "$SVC" -g "$SVC" -m 755 "$SVC_HOME/.config" "$SVC_HOME/.config/containers" \
		"$QD" "$SVC_HOME/.config/systemd" "$UD"

		# Ai - Podman turns this into searxng.service; it counts as started only
		#      once the health check passes, so a version that won't come up
		#      counts as failed, and the daily update puts the old one back
	$SUDO tee "$QD/searxng.container" > /dev/null << EOF
# rebuild, 70-docker: private search, rootless, under $SVC
# started by searxng-proxy.socket on the first visit, stopped when unused

[Unit]
Description=Private search (SearXNG)
StopWhenUnneeded=true

[Container]
ContainerName=searxng
Image=$SX_IMAGE
AutoUpdate=registry
PublishPort=127.0.0.1:8081:8080
Volume=$SX_DIR/config:/etc/searxng
Volume=$SX_DIR/data:/var/cache/searxng
Environment=SEARXNG_BASE_URL=http://127.0.0.1:8080/
EnvironmentFile=$SX_DIR/env
NoNewPrivileges=true
HealthCmd=wget -q --spider http://127.0.0.1:8080/healthz
HealthStartupCmd=wget -q --spider http://127.0.0.1:8080/healthz
HealthStartupInterval=1s
HealthStartupRetries=120
HealthInterval=5m
Notify=healthy

[Service]
TimeoutStartSec=3min
EOF

	$SUDO tee "$UD/searxng-proxy.socket" > /dev/null << EOF
# rebuild, 70-docker: the doorbell, the first visit starts search

[Unit]
Description=Private search's doorbell

[Socket]
ListenStream=127.0.0.1:8080
$SX_TAILNET

[Install]
WantedBy=sockets.target
EOF

	$SUDO tee "$UD/searxng-proxy.service" > /dev/null << 'EOF'
# rebuild, 70-docker: passes visits on to search; after 15 minutes without
# one it exits, and search, no longer needed, stops with it
# Wants, not Requires: if search won't start, a visit fails at once and the
# doorbell keeps listening; the next visit after it exits tries search again

[Unit]
Description=Private search's doorbell, passing visits on
Wants=searxng.service
After=searxng.service

[Service]
ExecStart=/usr/lib/systemd/systemd-socket-proxyd --exit-idle-time=15min 127.0.0.1:8081
EOF

		# Ai - Podman only updates a service that is running, so this wakes
		#      search, updates it, and lets it go back to sleep; rollback is on
		#      by default; old images are cleared once the update is done
	$SUDO tee "$UD/selfhost-update.service" > /dev/null << 'EOF'
# rebuild, 70-docker: the daily update for the self hosted services

[Unit]
Description=Update the self hosted services, back to the old version if a new one won't start
Wants=searxng.service
After=searxng.service

[Service]
Type=oneshot
ExecStart=/usr/bin/podman auto-update
ExecStartPost=/usr/bin/podman image prune --force
EOF

	$SUDO tee "$UD/selfhost-update.timer" > /dev/null << 'EOF'
# rebuild, 70-docker: once a day; a missed day runs at the next power-on

[Unit]
Description=Update the self hosted services once a day

[Timer]
OnCalendar=*-*-* 04:30
RandomizedDelaySec=15min
Persistent=true

[Install]
WantedBy=timers.target
EOF

	$SUDO chown "$SVC:$SVC" "$QD/searxng.container" "$UD/searxng-proxy.socket" \
		"$UD/searxng-proxy.service" "$UD/selfhost-update.service" "$UD/selfhost-update.timer"

	soft "download search" limited pull search "${SVC_RUN[@]}" "${PULL[@]}" "$SX_IMAGE"

	run "load selfhost's services" svc_ctl daemon-reload
		# Ai - a doorbell that gave up on an earlier failure listens again
	soft "clear old failures" svc_ctl reset-failed
	run "doorbell and daily update on" svc_ctl enable selfhost-update.timer searxng-proxy.socket
		# Ai - a rerun picks up a changed doorbell or timer
	run "restart the doorbell" door_again searxng
	run "restart the daily update" svc_ctl restart selfhost-update.timer

	if ip link show tailscale0 &> /dev/null; then
		soft "search on tailnet" $SUDO ufw allow in on tailscale0 to any port 8080 proto tcp
	fi

	note "search at http://127.0.0.1:8080, it starts when you open it"
	[[ -n "$TS_IP" ]] && note "and at http://$TS_IP:8080 from your other devices"
fi



#    Odysseus


	# Ai - Odysseus, the AI workspace you kept after trying it beside Open
	#      WebUI in December, and llama.cpp, which runs the models for it
	#      both run under selfhost, like search, and start when you open
	#      http://127.0.0.1:7000 or type odysseus; 15 minutes after your last
	#      visit both stop, and llama.cpp empties the graphics card after 5
	#      idle minutes even while Odysseus runs
	#      models are .gguf files you drop in /home/ai/models; settings.ini
	#      there holds a model's own settings, like Qwen's, which loops
	#      without them
	#      Odysseus is pinned in configs/versions.conf and changes only when
	#      the pin moves, your call 12 December

source "$REPO/configs/versions.conf"

OD_DIR="$SVC_HOME/odysseus"
MODELS=/home/ai/models

od_listening()  { contains "$(capture ss -Hltn 'sport = :7000')" '127.0.0.1:7000'; }
	# Ai - this rings the doorbell, so it starts Odysseus, which stops again
od_opens()      { curl -fsS -o /dev/null --max-time 300 http://127.0.0.1:7000/; }
	# Ai - Odysseus reads search's results as JSON, which search refuses
	#      until its settings allow it
sx_gives_json() { $SUDO grep -qE '^\s*-\s*json\s*$' "$SX_DIR/config/settings.yml"; }
	# Ai - the browser tool in Odysseus's saved folder is the pinned version,
	#      with npm's own fingerprint for it
od_browser_pinned() {
	$SUDO python3 -I - "$OD_DIR/data/local/npm-cache" "$ODYSSEUS_BROWSER_MCP" \
		"$ODYSSEUS_BROWSER_MCP_INTEGRITY" << 'PYEOF'
import glob, json, sys
cache, version, integrity = sys.argv[1:4]
for lock in glob.glob(cache + "/_npx/*/node_modules/.package-lock.json"):
    try:
        mcp = json.load(open(lock))["packages"]["node_modules/@playwright/mcp"]
    except (OSError, ValueError, KeyError):
        continue
    if mcp.get("version") == version and mcp.get("integrity") == integrity:
        sys.exit(0)
sys.exit(1)
PYEOF
}
	# Ai - Odysseus's log says when its browser tool is connected
od_browser_started() {
	local i
	for i in {1..30}; do
		grep -q 'server registered: Built-in: Browser' \
			< <($SUDO journalctl _UID="$SVC_UID" --since "$OD_SINCE" -o cat 2> /dev/null) && return 0
		sleep 2
	done
	return 1
}

if contains "$WANT" "odysseus"; then
	section "Odysseus"


## Llama

	if [[ "${HAS_NVIDIA:-no}" == yes ]]; then
		pac llama-cpp ggml-cuda
	else
		pac llama-cpp
	fi

		# Ai - the folder is yours, so a model is one copy away; selfhost may
		#      read it and nothing else of /home
	$SUDO install -d -o "$USERNAME" -g "$(id -gn "$USERNAME")" -m 755 "$MODELS"

	if [[ -e "$MODELS/settings.ini" ]]; then
		note "your model settings stay as they are"
	else
		$SUDO install -o "$USERNAME" -g "$(id -gn "$USERNAME")" -m 644 /dev/stdin "$MODELS/settings.ini" << 'EOF'
; llama.cpp's settings for the models in this folder
; A model needs a section only when its makers give settings that llama.cpp
; does not use on its own. Name the section after the file, without .gguf,
; then refresh the list:  curl -s 'http://127.0.0.1:18089/models?reload=1'
; A section for a file that is not here shows in the list but cannot load,
; so the two below wait behind ; until their file is in this folder.
;
; Your two from the trial on this PC, December 2026: Qwen's own sampling,
; which stops its thinking loops; the room for a conversation and the
; longest answer, as measured on your RTX 3060 Ti's 8 GB.
;
; The 9b, for chat:
; [qwen3.5-9b]
; ctx-size = 16384
; n-predict = 8192
; temp = 1.0
; top-k = 20
; top-p = 0.95
; min-p = 0
; presence-penalty = 1.5
;
; The 27b, bigger than the card: what fits goes on the card, the rest in
; memory, and a smaller room leaves more of it on the card:
; [qwen3.8-27b]
; ctx-size = 8192
; n-predict = 4096
; temp = 1.0
; top-k = 20
; top-p = 0.95
; min-p = 0
EOF
	fi

		# Ai - Arch's own llama.cpp service, with all its locks; it hides
		#      /home, so it is shown the models folder alone, read only
		#      one model at a time, one conversation, and a smaller memory
		#      for it, as measured on your card in December
	$SUDO install -d -o "$SVC" -g "$SVC" -m 755 "$UD/llama-server.service.d"
	$SUDO tee "$UD/llama-server.service.d/rebuild.conf" > /dev/null << EOF
# rebuild, 70-docker: llama.cpp for Odysseus, models from $MODELS
# started with Odysseus, stopped with it

[Unit]
StopWhenUnneeded=true

[Service]
ExecStart=
ExecStart=/usr/bin/llama-server --models-dir $MODELS --models-preset $MODELS/settings.ini --models-max 1 --host 127.0.0.1 --port 18089 -np 1 -ctk q8_0 -ctv q8_0 --sleep-idle-seconds 300
BindReadOnlyPaths=$MODELS
EOF
	$SUDO chown "$SVC:$SVC" "$UD/llama-server.service.d/rebuild.conf"


## Search json

	if $SUDO test -e "$SX_DIR/config/settings.yml"; then
		if sx_gives_json; then
			note "search already answers Odysseus"
		elif $SUDO grep -q '^search:' "$SX_DIR/config/settings.yml"; then
			flag "search's settings have a search: part already; add json under its formats by hand"
		else
			printf '\nsearch:\n  formats:\n    - html\n    - json\n' \
				| $SUDO tee -a "$SX_DIR/config/settings.yml" > /dev/null
			soft "search reads its new settings" svc_ctl try-restart searxng.service
		fi
	else
			# Ai - search writes its own settings at its first start; this is
			#      the same, plus the JSON Odysseus reads; the secret comes from
			#      search's env file
		$SUDO install -o "$SVC" -g "$SVC" -m 644 /dev/stdin "$SX_DIR/config/settings.yml" << 'EOF'
use_default_settings: true
server:
  image_proxy: true
search:
  formats:
    - html
    - json
EOF
	fi


## Containers

	$SUDO install -d -o "$SVC" -g "$SVC" -m 700 "$OD_DIR"
	for d in data data/ssh data/huggingface data/local logs chroma ntfy; do
		$SUDO install -d -o "$SVC" -g "$SVC" -m 755 "$OD_DIR/$d"
	done

		# Ai - npm's settings inside Odysseus, for its browser tool: its cache
		#      in Odysseus's saved folder, offline, and only versions published
		#      before the pinned date, so Odysseus's request for the newest gets
		#      the pinned version and nothing is downloaded at start
	$SUDO tee "$OD_DIR/npmrc" > /dev/null << EOF
# rebuild, 70-docker: npm inside Odysseus, for its browser tool
offline=true
cache=/app/.local/npm-cache
before=$ODYSSEUS_BROWSER_MCP_BEFORE
update-notifier=false
fund=false
audit=false
EOF
	$SUDO chown "$SVC:$SVC" "$OD_DIR/npmrc"

		# Ai - Odysseus's own compose file, turned into Podman services: its
		#      memory (ChromaDB) and its alerts (ntfy) beside it, its own copy
		#      of search left out
		#      it reaches llama.cpp, search and its memory on this PC through
		#      pasta's -T, and nothing else of this PC's own ports
		#      it counts as started once it answers, so the doorbell holds
		#      your first visit until the page is there
	$SUDO tee "$QD/odysseus.container" > /dev/null << EOF
# rebuild, 70-docker: Odysseus, rootless, under $SVC
# started by odysseus-proxy.socket on the first visit, stopped when unused

[Unit]
Description=Odysseus, the AI workspace
StopWhenUnneeded=true
Wants=llama-server.service odysseus-chroma.service odysseus-ntfy.service
After=llama-server.service odysseus-chroma.service odysseus-ntfy.service

[Container]
ContainerName=odysseus
Image=$ODYSSEUS_IMAGE
Network=pasta:-T,18089,-T,8080,-T,8100
PublishPort=127.0.0.1:7001:7000
Volume=$OD_DIR/data:/app/data
Volume=$OD_DIR/logs:/app/logs
Volume=$OD_DIR/data/ssh:/app/.ssh
Volume=$OD_DIR/data/huggingface:/app/.cache/huggingface
Volume=$OD_DIR/data/local:/app/.local
Environment=AUTH_ENABLED=true
Environment=LLM_HOST=127.0.0.1
Environment=LLM_HOSTS=127.0.0.1
Environment=LM_STUDIO_URL=http://127.0.0.1:18089
Environment=SEARXNG_INSTANCE=http://127.0.0.1:8080
Environment=CHROMADB_HOST=127.0.0.1
Environment=CHROMADB_PORT=8100
Volume=$OD_DIR/npmrc:/etc/npmrc:ro
Environment=npm_config_cache=/app/.local/npm-cache
Environment=ODYSSEUS_BROWSER_MCP_REQUIRE_CACHE=1
HealthCmd=python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:7000/', timeout=5)"
HealthStartupCmd=python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:7000/', timeout=5)"
HealthStartupInterval=2s
HealthStartupRetries=150
HealthInterval=5m
Notify=healthy

[Service]
TimeoutStartSec=6min
EOF

	$SUDO tee "$QD/odysseus-chroma.container" > /dev/null << EOF
# rebuild, 70-docker: Odysseus's memory, started and stopped with it

[Unit]
Description=Odysseus's memory (ChromaDB)
StopWhenUnneeded=true

[Container]
ContainerName=odysseus-chroma
Image=$ODYSSEUS_CHROMA_IMAGE
PublishPort=127.0.0.1:8100:8000
Volume=$OD_DIR/chroma:/data
Environment=ANONYMIZED_TELEMETRY=FALSE
NoNewPrivileges=true
EOF

	$SUDO tee "$QD/odysseus-ntfy.container" > /dev/null << EOF
# rebuild, 70-docker: Odysseus's alerts, started and stopped with it

[Unit]
Description=Odysseus's alerts (ntfy)
StopWhenUnneeded=true

[Container]
ContainerName=odysseus-ntfy
Image=$ODYSSEUS_NTFY_IMAGE
Exec=serve
PublishPort=127.0.0.1:8091:80
Volume=$OD_DIR/ntfy:/var/cache/ntfy
Environment=NTFY_BASE_URL=http://localhost:8091
NoNewPrivileges=true
EOF

	$SUDO tee "$UD/odysseus-proxy.socket" > /dev/null << 'EOF'
# rebuild, 70-docker: the doorbell, the first visit starts Odysseus

[Unit]
Description=Odysseus's doorbell

[Socket]
ListenStream=127.0.0.1:7000

[Install]
WantedBy=sockets.target
EOF

	$SUDO tee "$UD/odysseus-proxy.service" > /dev/null << 'EOF'
# rebuild, 70-docker: passes visits on to Odysseus; after 15 minutes without
# one it exits, and Odysseus, its helpers and llama.cpp stop with it

[Unit]
Description=Odysseus's doorbell, passing visits on
Wants=odysseus.service
After=odysseus.service

[Service]
ExecStart=/usr/lib/systemd/systemd-socket-proxyd --exit-idle-time=15min 127.0.0.1:7001
EOF

	$SUDO chown "$SVC:$SVC" "$QD/odysseus.container" "$QD/odysseus-chroma.container" \
		"$QD/odysseus-ntfy.container" "$UD/odysseus-proxy.socket" "$UD/odysseus-proxy.service"

		# Ai - pinned images carry no name of their own, and the daily clean up
		#      would take a nameless image for an old one; the name keeps them
	for img in "$ODYSSEUS_IMAGE" "$ODYSSEUS_CHROMA_IMAGE" "$ODYSSEUS_NTFY_IMAGE"; do
		soft "download ${img%%@*}" limited pull odysseus "${SVC_RUN[@]}" "${PULL[@]}" "$img"
		soft "name ${img%%@*}" as_svc podman tag "$img" "${img%%@*}"
	done

		# Ai - the browser tool, fetched once and checked against npm's
		#      fingerprint: as Odysseus's own user, 1000 with home /app, the way
		#      its start script runs it, into its saved .local folder
		#      (slice 4, step 5; your call 12 December: keep it, pinned)
	if od_browser_pinned; then
		note "browser tool $ODYSSEUS_BROWSER_MCP already in place"
	else
		soft "odysseus's folder for its own user" as_svc podman unshare chown 1000:1000 "$OD_DIR/data/local"
		soft "download the browser tool $ODYSSEUS_BROWSER_MCP" limited pull odysseus "${SVC_RUN[@]}" \
			podman run --rm -v "$OD_DIR/data/local:/app/.local" --entrypoint gosu "${ODYSSEUS_IMAGE%%@*}" \
			1000:1000 env -i HOME=/app PATH=/usr/local/bin:/usr/bin:/bin \
			npm_config_cache=/app/.local/npm-cache npm_config_before="$ODYSSEUS_BROWSER_MCP_BEFORE" \
			npm_config_update_notifier=false npm_config_fund=false npm_config_audit=false \
			npx -y "@playwright/mcp@$ODYSSEUS_BROWSER_MCP" --version
		od_browser_pinned || flag "the browser tool in the cache does not match npm's fingerprint for $ODYSSEUS_BROWSER_MCP"
	fi

	run "load Odysseus's services" svc_ctl daemon-reload
	soft "clear old failures" svc_ctl reset-failed
	soft "restart Odysseus if it runs, for new settings" svc_ctl try-restart odysseus.service
	run "Odysseus's doorbell on" svc_ctl enable odysseus-proxy.socket
	run "restart Odysseus's doorbell" door_again odysseus


## Command

		# Ai - odysseus opens it, odysseus stop empties the graphics card at
		#      once, odysseus password shows the first login's password
	$SUDO tee /usr/local/bin/odysseus > /dev/null << EOF
#!/usr/bin/env bash
# rebuild, 70-docker: open, empty or check Odysseus
#   odysseus           open it in LibreWolf and stay; Ctrl+C here, or closing
#                      this window, empties the graphics card
#   odysseus start     open it and return
#   odysseus stop      empty the graphics card now; Odysseus stops by itself
#                      15 minutes after you last use it
#   odysseus status    what is running and which model is loaded
#   odysseus password  the first login's password, asks the admin password

set -euo pipefail

URL=http://127.0.0.1:7000
LLAMA=http://127.0.0.1:18089

loaded() {
	curl -fsS --max-time 5 "\$LLAMA/models" 2> /dev/null \\
		| python3 -c 'import json,sys; [print(m["id"]) for m in json.load(sys.stdin)["data"] if (m.get("status") or {}).get("value") == "loaded"]' \\
		2> /dev/null || true
}

open_browser() {
	# local services open in LibreWolf, Mullvad Browser stays for the web;
	# its own session, so Ctrl+C or closing this window leaves it open
	setsid -f "\$(command -v librewolf || echo xdg-open)" "\$URL" > /dev/null 2>&1
}

free_card() {
	for m in \$(loaded); do
		curl -fsS -o /dev/null --max-time 30 -H 'Content-Type: application/json' \\
			-d "{\"model\": \"\$m\"}" "\$LLAMA/models/unload" || true
		echo "llama.cpp   \$m unloading"
	done
	# unloading finishes a few seconds after llama.cpp says yes
	for _ in \$(seq 1 30); do
		[[ -z "\$(loaded)" ]] && break
		sleep 1
	done
	if [[ -n "\$(loaded)" ]]; then
		echo "llama.cpp   still holds \$(loaded | tr '\n' ' '); try again in a minute" >&2
		return 1
	fi
	echo "llama.cpp   graphics card free"
	echo "Odysseus    stops by itself 15 minutes after you last used it"
}

CMD="\${1:-open}"
# the window that waits; a second odysseus only opens the browser
PIDFILE="\${XDG_RUNTIME_DIR:-/tmp}/odysseus-open.pid"

case "\$CMD" in
	open|launch|start)
		if [[ "\$CMD" != start && -s "\$PIDFILE" ]] \\
			&& grep -qa odysseus "/proc/\$(< "\$PIDFILE")/cmdline" 2> /dev/null; then
			open_browser
			echo "Odysseus    already open in another window; Ctrl+C there empties the graphics card"
			exit 0
		fi
		echo "Odysseus    opening, the first start takes up to a minute..."
		if ! curl -fsS -o /dev/null --max-time 300 "\$URL/"; then
			echo "Odysseus    did not answer; see: sudo journalctl _UID=\$(id -u $SVC) -n 50" >&2
			exit 1
		fi
		echo "Odysseus    ready at \$URL"
		open_browser
		[[ "\$CMD" == start ]] && exit 0

		echo "\$\$" > "\$PIDFILE"
		NAP=
		trap 'rm -f "\$PIDFILE"; [[ -z "\$NAP" ]] || kill "\$NAP" 2> /dev/null || true' EXIT
		on_close() {
			# a closed window has no screen left to write to, so nothing here
			# may stop the rest; a second Ctrl+C waits for this one
			set +e
			trap '' INT TERM HUP
			echo
			free_card
			exit 0
		}
		trap on_close INT TERM HUP
		echo
		echo "Ctrl+C here, or closing this window, empties the graphics card."
		sleep infinity &
		NAP=\$!
		wait "\$NAP"
		;;
	stop)
		free_card
		;;
	status)
		if curl -fsS -o /dev/null --max-time 2 "\$LLAMA/models" 2> /dev/null; then
			echo "Odysseus    running at \$URL"
			M="\$(loaded | tr '\n' ' ')"
			echo "llama.cpp   \${M:-no model loaded, graphics card free}"
		else
			echo "Odysseus    asleep, opens at \$URL or with: odysseus"
		fi
		;;
	password)
		grep -am1 'Temporary password' < <(sudo journalctl _UID="\$(id -u $SVC)" --no-pager -o cat 2> /dev/null) \\
			|| echo "no first password found; it shows once, at Odysseus's very first start"
		;;
	*)
		echo "usage: odysseus [open | stop | status | password]" >&2
		exit 2
		;;
esac
EOF
	$SUDO chmod 755 /usr/local/bin/odysseus
	trial_aside odysseus

		# Ai - the launcher entry opens a window that runs odysseus, so Ctrl+C
		#      there, or closing it, empties the graphics card; Super+O
		#      (dream/keys.json) opens the same; if Odysseus does not answer, the
		#      window stays until Enter so the reason can be read
		#      (your call 15 December)
		#      the full path, so nothing in your home answers instead
	$SUDO tee /usr/share/applications/rebuild-odysseus.desktop > /dev/null << 'APPEOF'
[Desktop Entry]
Type=Application
Name=Odysseus
GenericName=Local AI
Comment=Opens Odysseus in LibreWolf; Ctrl+C in its window empties the graphics card
Exec=kitty --title Odysseus bash -c "/usr/local/bin/odysseus open || read -r -p 'Press Enter to close ' _"
Icon=/usr/local/share/icons/rebuild-odysseus.png
Terminal=false
Categories=Utility;
Keywords=AI;chat;llama;
StartupNotify=false
APPEOF

		# Ai - its own icon, from its own image, so nothing of Odysseus is
		#      kept in this repo
	od_icon() {
		local tmp rc=0
		tmp="$(mktemp)"
		as_svc podman run --rm --network none --entrypoint cat "${ODYSSEUS_IMAGE%%@*}" \
			/app/static/icons/icon-512.png > "$tmp" || rc=$?
		[[ $rc == 0 && -s "$tmp" ]] && $SUDO install -Dm644 "$tmp" /usr/local/share/icons/rebuild-odysseus.png || rc=1
		rm -f "$tmp"
		return "$rc"
	}
	soft "odysseus's icon" od_icon

	note "Odysseus at http://127.0.0.1:7000, it starts when you open it"
	note "drop models (.gguf files) in $MODELS"
fi



#    ComfyUI


	# Ai - ComfyUI, which makes pictures, by its own installer, comfy-cli,
	#      instead of a stranger's Docker image, your calls 15 December
	#      it runs under an account of its own, comfyui, apart from search and
	#      Odysseus too: custom nodes are code from strangers, and there they
	#      reach ComfyUI's own files and nothing of yours
	#      nothing runs at night: when you open it and its last update is over
	#      a week old, it updates first, and goes back by itself if the new
	#      version won't start; how is in scripts/comfyui-run.sh
	#      without an NVIDIA card it is left out; COMFY_CPU=1 in front of the
	#      stage puts it on the processor, for the test VM only

CU=comfyui
CU_HOME=/var/lib/comfyui
CU_SHARE=/home/ai/comfyui
CU_RUN=/usr/local/libexec/rebuild-comfyui
CU_UNIT=/etc/systemd/system/comfyui.service
CU_BACK=/etc/systemd/system/comfyui-previous.service
CU_POLKIT=/etc/polkit-1/rules.d/50-rebuild-comfyui.rules
CU_ENTRY=/usr/share/applications/rebuild-comfyui.desktop
CU_URL=http://127.0.0.1:8188

CU_HERE=no
if contains "$WANT" "comfyui"; then
	if [[ "${HAS_NVIDIA:-no}" == yes || "${COMFY_CPU:-0}" == 1 ]]; then
		CU_HERE=yes
	else
		section "ComfyUI"
		note "skipping comfyui, it needs an NVIDIA card and this machine has none"
	fi
fi

as_cu() { $SUDO runuser -u "$CU" -- env -C / HOME="$CU_HOME" "$@"; }

	# Ai - opened for a moment and stopped again, unless you have it open
	#      the update waits for you: tried, touched now, puts it off a day
	#      whether its page answers is looked at too, but only said: a curl
	#      question you left unanswered in the watcher refuses that look until
	#      the next restart, and nothing is wrong with ComfyUI then
cu_opens() {
	local rc=0 mine=no
	if ! systemctl is-active --quiet comfyui.service; then
		mine=yes
		as_cu touch "$CU_HOME/tried"
		$SUDO systemctl start comfyui.service || return 1
	fi
	[[ "$(ss -Hltn 'sport = :8188' | awk '{print $4}')" == 127.0.0.1:8188 ]] || rc=1
	as_cu curl -fsS -o /dev/null --max-time 10 "$CU_URL/system_stats" && CU_SAID=yes
	[[ "$mine" == no ]] || $SUDO systemctl stop comfyui.service
	return "$rc"
}
CU_SAID=no
cu_fenced()   { [[ "$(systemctl show -P ProtectHome,ProtectSystem,NoNewPrivileges comfyui.service | sort | tr '\n' ' ')" == "strict tmpfs yes " ]]; }
	# Ai - asked as each account, in the folder the other one writes in
cu_shared()   { as_cu test -w "$CU_SHARE/output" && test -w "$CU_SHARE/output" && test -w "$CU_SHARE/models"; }
cu_no_home()  { ! as_cu test -r "$HOME" && ! as_cu test -x "$HOME"; }

if [[ "$CU_HERE" == yes ]]; then
	section "ComfyUI"


## Account

		# Ai - uv brings the Python that comfy-cli and ComfyUI run on, acl lets
		#      two accounts share a folder, jq reads comfy-cli's answers
	pac uv git acl jq

	if id -u "$CU" &> /dev/null; then
		note "the $CU account already exists"
	else
		run "make the $CU account" $SUDO useradd --system --no-create-home \
			--home-dir "$CU_HOME" --shell /usr/bin/nologin --comment "ComfyUI" "$CU"
	fi

		# Ai - 10 GB that changes weekly lives in a subvolume of its own, which
		#      keeps it out of the system's rewind points
	if [[ ! -e "$CU_HOME" ]]; then
		if [[ "$(stat -f -c %T /var/lib)" == btrfs ]]; then
			run "keep ComfyUI out of rewind points" $SUDO btrfs subvolume create "$CU_HOME"
		else
			$SUDO mkdir "$CU_HOME"
		fi
	fi
	$SUDO chown "$CU:$CU" "$CU_HOME"
	$SUDO chmod 755 "$CU_HOME"


## Folders

		# Ai - models, input, output and user, which holds your workflows, are
		#      yours, and ComfyUI's account may read and write in them: an ACL
		#      names both accounts, also for every file either one adds later,
		#      so you need no group and no new login
		#      what the Docker ComfyUI kept in basedir is used where it is
	$SUDO install -d -o "$USERNAME" -g "$(id -gn "$USERNAME")" -m 755 "$CU_SHARE"
	for d in models input output user; do
		if [[ ! -e "$CU_SHARE/$d" && -d "$CU_SHARE/basedir/$d" ]]; then
			$SUDO ln -s "basedir/$d" "$CU_SHARE/$d"
			note "using the $d the old ComfyUI left in basedir"
		fi
		[[ -e "$CU_SHARE/$d" ]] || $SUDO mkdir "$CU_SHARE/$d"
		D="$(readlink -f "$CU_SHARE/$d")"
		$SUDO chown -R "$USERNAME:$(id -gn "$USERNAME")" "$D"
		$SUDO chmod -R u+rwX,g+rwX,o-rwx "$D"
		$SUDO setfacl -R -m "u:$CU:rwX,u:$USERNAME:rwX" "$D"
		$SUDO find "$D" -type d -exec setfacl -d -m "u:$CU:rwx,u:$USERNAME:rwx,o::---" {} +
	done
	for d in run basedir/custom_nodes; do
		[[ -d "$CU_SHARE/$d" ]] || continue
		note "the old ComfyUI's $CU_SHARE/$d is no longer used, delete it when you like"
	done


## Docker's copy

		# Ai - the Docker ComfyUI, from before, would fight for port 8188; its
		#      container goes, its files stay
	if command -v docker &> /dev/null && $SUDO docker info &> /dev/null; then
		OLD="$(capture $SUDO docker ps -a --format '{{.Names}}')"
		if [[ $'\n'"$OLD"$'\n' == *$'\n'comfyui$'\n'* ]]; then
			soft "remove docker's old comfyui" $SUDO docker rm -f comfyui
		fi
	fi
	$SUDO rm -f "$STACKS_DIR/comfyui/compose.yaml" "$STACKS_DIR/comfyui/.env"
	[[ ! -d "$STACKS_DIR/comfyui" ]] || $SUDO rmdir --ignore-fail-on-non-empty "$STACKS_DIR/comfyui"


## Install

		# Ai - its downloads come to a question in the connection watcher when
		#      it is already here; at first install it is not, and 85-connections
		#      writes the same rule
	if pacman -Qq opensnitch &> /dev/null; then
		os_allow_comfyui
		os_settle
	fi

	$SUDO install -D -m 755 "$SCRIPTS/comfyui-run.sh" "$CU_RUN"
	$SUDO install -m 755 "$SCRIPTS/comfyui.sh" /usr/local/bin/comfyui

	CU_FOR=nvidia
	CU_ARGS=""
	[[ "${HAS_NVIDIA:-no}" == yes ]] || { CU_FOR=cpu; CU_ARGS=--cpu; }

	if [[ -e "$CU_HOME/updated" ]]; then
		note "ComfyUI is already installed, it updates when you open it"
	else
		note "ComfyUI and its Python parts are several GB, this takes a while"
	fi
		# Ai - build, for its 30 minutes a try; pip keeps what it has already
		#      downloaded, so a second try goes on from there
	run "install ComfyUI" limited build ComfyUI \
		$SUDO runuser -u "$CU" -- env -C / HOME="$CU_HOME" \
		"$CU_RUN" install "$COMFY_CLI" "$CU_FOR"


## Service

		# Ai - the fence, line by line the one Arch put around its own
		#      llama.cpp service, which uses the same card:
		#        files    all of the system read only, /home hidden but for the
		#                 four folders above, backups and games out of sight
		#        card     every device is closed but NVIDIA's; /dev is the real
		#                 one, so the driver's files stay where CUDA looks
		#                 modprobe@nvidia_uvm loads CUDA's own driver part first,
		#                 the fence would not let ComfyUI load it itself
		#        network  it can listen on 8188 only, and ComfyUI gives the
		#                 address, 127.0.0.1; it goes out to the internet for
		#                 models and nodes, never to devices at home or on the
		#                 tailnet
		#      Type=notify: started means ComfyUI is up; no time limit there,
		#      an update may come first, and comfyui-run.sh has its own limits
	$SUDO tee "$CU_UNIT" > /dev/null << EOF
# rebuild, 70-docker: ComfyUI, under its own account, $CU
# started and stopped by the comfyui command, never by itself

[Unit]
Description=ComfyUI
Wants=modprobe@nvidia_uvm.service
After=modprobe@nvidia_uvm.service network.target

[Service]
Type=notify
NotifyAccess=all
User=$CU
Group=$CU
UMask=0002
WorkingDirectory=$CU_HOME
Environment=COMFY_ARGS=$CU_ARGS
ExecStart=$CU_RUN serve
TimeoutStartSec=infinity
TimeoutStopSec=30
KillMode=mixed

NoNewPrivileges=yes
ProtectSystem=strict
ReadWritePaths=$CU_HOME
ProtectHome=tmpfs
BindPaths=$CU_SHARE
InaccessiblePaths=-/mnt -/games -/srv -/run/media
PrivateTmp=yes

DevicePolicy=closed
DeviceAllow=char-nvidia rw
DeviceAllow=char-nvidiactl rw
DeviceAllow=char-nvidia-uvm rw

SocketBindDeny=any
SocketBindAllow=tcp:8188
IPAddressDeny=10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16 100.64.0.0/10 fc00::/7 fe80::/10
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK

CapabilityBoundingSet=
ProtectProc=invisible
ProtectHostname=yes
ProtectClock=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectKernelLogs=yes
ProtectControlGroups=yes
PrivateIPC=yes
RestrictNamespaces=yes
RestrictRealtime=yes
RestrictSUIDSGID=yes
LockPersonality=yes
SystemCallArchitectures=native
SystemCallFilter=@system-service
SystemCallFilter=~@privileged
SystemCallErrorNumber=EPERM
EOF

	$SUDO tee "$CU_BACK" > /dev/null << EOF
# rebuild, 70-docker: puts back the ComfyUI from before the last update
# started by: comfyui previous

[Unit]
Description=ComfyUI, back to the previous version
Conflicts=comfyui.service
After=comfyui.service

[Service]
Type=oneshot
User=$CU
Group=$CU
ExecStart=$CU_RUN previous
NoNewPrivileges=yes
ProtectSystem=strict
ReadWritePaths=$CU_HOME
ProtectHome=yes
PrivateTmp=yes
PrivateNetwork=yes
EOF

		# Ai - you start and stop these two services without the admin
		#      password; any other service, or anything else done to these,
		#      asks for it as before (polkit(8), org.freedesktop.systemd1)
	$SUDO tee "$CU_POLKIT" > /dev/null << EOF
// rebuild, 70-docker: $USERNAME starts and stops ComfyUI without a password
polkit.addRule(function(action, subject) {
	if (action.id != "org.freedesktop.systemd1.manage-units" || subject.user != "$USERNAME")
		return polkit.Result.NOT_HANDLED;
	var unit = action.lookup("unit"), verb = action.lookup("verb");
	if (unit == "comfyui.service" && (verb == "start" || verb == "stop"))
		return polkit.Result.YES;
	if (unit == "comfyui-previous.service" && verb == "start")
		return polkit.Result.YES;
	return polkit.Result.NOT_HANDLED;
});
EOF
	$SUDO chmod 644 "$CU_POLKIT"

	run "load ComfyUI's service" $SUDO systemctl daemon-reload


## Launcher

		# Ai - a window that runs comfyui, so Ctrl+C there, or closing it,
		#      stops ComfyUI; Super+Shift+C (dream/keys.json) opens
		#      the same; when it did not open, the window waits for Enter so
		#      the reason can be read
		#      the full path, so nothing in your home answers instead; kitty
		#      would ask before closing a window with something running in it,
		#      and here closing is the way to stop
	cu_entry() {
		$SUDO tee "$1" > /dev/null << APPEOF
[Desktop Entry]
Type=Application
Name=$2
GenericName=AI pictures
Comment=$3
Exec=kitty -o confirm_os_window_close=0 --title ComfyUI bash -c "/usr/local/bin/comfyui $4 || read -r -p 'Press Enter to close ' _"
Icon=/usr/local/share/icons/rebuild-comfyui.svg
Terminal=false
Categories=Graphics;
Keywords=AI;image;picture;
StartupNotify=false
APPEOF
	}
	cu_entry "$CU_ENTRY" "ComfyUI" "Opens ComfyUI in LibreWolf; Ctrl+C in its window stops it" open
	cu_entry "${CU_ENTRY%.desktop}-previous.desktop" "ComfyUI: previous version" \
		"Puts back the ComfyUI from before its last update, then opens it" previous

		# Ai - its own icon, from its own package, so nothing of ComfyUI is
		#      kept in this repo
	cu_icon() {
		local from
		from="$(find "$CU_HOME/ComfyUI/.venv/lib" -path '*/comfyui_frontend_package/*' -name comfy-logo-single.svg)"
		[[ -s "$from" ]] && $SUDO install -Dm644 "$from" /usr/local/share/icons/rebuild-comfyui.svg
	}
	soft "comfyui's icon" cu_icon

	trial_aside comfyui

		# Ai - a ComfyUI set up by hand in that same folder: the new one uses its
		#      models, pictures and workflows, but no node packs, which are code
		#      from strangers and need parts the new one does not have
	if [[ -f "$CU_SHARE/main.py" ]]; then
		PACKS="$({ find "$CU_SHARE/custom_nodes" -mindepth 1 -maxdepth 1 -type d ! -name '.*' ! -name '__*' 2> /dev/null || true; } | wc -l)"
		todo "ComfyUI uses your models, pictures and workflows where they are, in $CU_SHARE.
Nothing to move; keep that folder.
It starts without the $PACKS node packs of the ComfyUI from before. When a workflow
asks for one, install it again: Manager in ComfyUI's window.
Their names:  ls $CU_SHARE/custom_nodes"
	fi

	note "ComfyUI opens with: comfyui, from the launcher, or with Super+Shift+C"
	note "models go in $CU_SHARE/models, pictures come out in $CU_SHARE/output"
fi


#    Ollama


section "Ollama"

ollama_answers() { curl -fsS --max-time 3 http://127.0.0.1:11434/api/version > /dev/null 2>&1; }

	# Ai - native package, not a container
	#      the container adds gpu plumbing for no benefit on a machine that
	#      already has the driver installed

if [[ "${WANT_OLLAMA:-yes}" == yes ]]; then

	if [[ "${HAS_NVIDIA:-no}" == yes ]]; then
		pac ollama-cuda
	else
		pac ollama
	fi

		# Ai - models are large, keep them on the data disk
		#      the packaged service runs as its own user and hides all of /home
		#      from itself with ProtectHome, so the models folder was out of its
		#      reach and the service died a moment after starting
		#      ProtectHome=tmpfs with BindPaths shows it that one folder only,
		#      the rest of /home stays hidden, and the folder belongs to it
	OLLAMA_USER="$(systemctl show -p User --value ollama.service 2>/dev/null || true)"
	OLLAMA_USER="${OLLAMA_USER:-ollama}"

	$SUDO mkdir -p /home/ai/ollama

	if id -u "$OLLAMA_USER" &> /dev/null; then
		$SUDO chown -R "$OLLAMA_USER:$OLLAMA_USER" /home/ai/ollama
	else
		flag "no $OLLAMA_USER user, ollama may not be able to save models"
	fi

	$SUDO mkdir -p /etc/systemd/system/ollama.service.d

	$SUDO tee /etc/systemd/system/ollama.service.d/rebuild.conf > /dev/null << 'EOF'
[Service]
Environment="OLLAMA_MODELS=/home/ai/ollama"
Environment="OLLAMA_HOST=127.0.0.1:11434"
ProtectHome=tmpfs
BindPaths=/home/ai/ollama
EOF

	run "reload systemd" $SUDO systemctl daemon-reload
	run "enable ollama"  $SUDO systemctl enable --now ollama
	run "restart ollama" $SUDO systemctl restart ollama

		# Ai - active is not proof, the old failure was active for one second
		#      an answer on its port is
	wait_for 20 ollama_answers || flag "ollama is not answering on 127.0.0.1:11434"

	note "pull a model with: ollama pull llama3.2"
else
	note "ollama turned off in $CONFIG"
fi



	# Ai - the checks and closing words for what runs without Docker
shared_checks() {
	if [[ "${WANT_OLLAMA:-yes}" == yes ]]; then
		check "ollama answers"     ollama_answers
	fi

	if contains "$WANT" "searxng"; then
		check "selfhost account"   id -u "$SVC"
		check "search downloaded"  as_svc podman image exists "$SX_IMAGE"
		check "search doorbell"    sx_listening
		check "search opens"       sx_opens
		check "daily update on"    svc_ctl is-enabled --quiet selfhost-update.timer
	fi

	if contains "$WANT" "odysseus"; then
		check "llama.cpp installed"  test -x /usr/bin/llama-server
		check "models folder"        test -d "$MODELS"
		check "odysseus downloaded"  as_svc podman image exists "${ODYSSEUS_IMAGE%%@*}"
		check "search gives json"    sx_gives_json
		check "odysseus doorbell"    od_listening
		check "browser tool pinned"  od_browser_pinned
		OD_SINCE=$(date '+%Y-%m-%d %H:%M:%S')
		check "odysseus opens"       od_opens
		warn  "browser tool started" od_browser_started
		check "odysseus command"     test -x /usr/local/bin/odysseus
		check "odysseus launcher"    test -f /usr/share/applications/rebuild-odysseus.desktop
		warn  "odysseus icon"        test -s /usr/local/share/icons/rebuild-odysseus.png
	fi

	if [[ "$CU_HERE" == yes ]]; then
		check "comfyui account"      id -u "$CU"
		check "comfyui installed"    test -e "$CU_HOME/updated"
		check "comfyui fenced"       cu_fenced
		check "comfyui can't reach your home" cu_no_home
		check "comfyui folders shared" cu_shared
		check "comfyui opens"        cu_opens
		warn  "comfyui's page answers" test "$CU_SAID" = yes
		check "comfyui command"      test -x /usr/local/bin/comfyui
		check "comfyui launchers"    test -f "$CU_ENTRY" -a -f "${CU_ENTRY%.desktop}-previous.desktop"
		warn  "comfyui icon"         test -s /usr/local/share/icons/rebuild-comfyui.svg
	fi
}

shared_end() {
	printf '  Self hosting ready.\n'
	printf '  Everything binds to 127.0.0.1 only. Nothing is on the internet.\n\n'

	if contains "$WANT" "searxng"; then
		printf '  Private search:  http://127.0.0.1:8080\n'
		printf '  It starts when you open it, and stops 15 minutes after you last\n'
		printf '  use it. Once a day it updates, and goes back to the old version\n'
		printf '  if a new one will not start.\n\n'
	fi

	if contains "$WANT" "odysseus"; then
		printf '  Odysseus:  http://127.0.0.1:7000, or type: odysseus\n'
		printf '  It starts when you open it, and stops 15 minutes after you last\n'
		printf '  use it. Drop models (.gguf files) in %s.\n' "$MODELS"
		printf '  First login: user admin, password from: odysseus password\n\n'
	fi

	if [[ "$CU_HERE" == yes ]]; then
		printf '  ComfyUI:  type comfyui, or Super+Shift+C\n'
		printf '  It runs until you press Ctrl+C in its window or close it. It updates\n'
		printf '  when you open it, at most once a week, and goes back by itself if a\n'
		printf '  new version will not start. Models go in %s/models.\n\n' "$CU_SHARE"
	fi
}



#    Docker, only when a service needs it


	# Ai - with no Docker service chosen, the stage checks its work and ends
	#      here; Docker is not installed
if [[ "$NEED_DOCKER" != yes ]]; then
	section "Verify"
	shared_checks
	verify_done
	stage_done
	section "End"
	shared_end
	exit 0
fi



#    Docker


section "Docker"


## Install

pac docker docker-compose docker-buildx


## Storage

	# Ai - overlay2 on top of btrfs, not the btrfs storage driver
	#      the btrfs driver is deprecated upstream
	#      @docker keeps compression, so no chattr +C here, the two are
	#      mutually exclusive and compression is worth more than the
	#      fragmentation it costs on a home machine

$SUDO mkdir -p /etc/docker

if [[ -f /etc/docker/daemon.json ]]; then
	note "daemon.json already present, leaving it alone"
else
	$SUDO tee /etc/docker/daemon.json > /dev/null << 'EOF'
{
  "storage-driver": "overlay2",
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
EOF
fi


## Service

	# Ai - only its door at boot: nothing on Docker starts by itself, and the
	#      service held up every start until the network was there. The first
	#      docker command wakes it
run "docker not at boot" $SUDO systemctl disable docker.service
run "enable docker's door" $SUDO systemctl enable --now docker.socket

	# Ai - docker info prints a page of text, only the answer matters here
docker_up() { $SUDO docker info > /dev/null 2>&1; }

wait_for 30 docker_up


## Group

	# Ai - deliberately NOT adding you to the docker group
	#      the group grants unmediated access to the daemon socket, which means
	#      anything running as you can mount the host root into a container and
	#      own the machine, with no password prompt anywhere
	#      sudo docker costs five keystrokes and closes that off
	#      day to day you use the browser and Portainer, not the terminal

	# Ai - capture then match, a pipe into grep -q can read as false here
DGROUPS="$(id -nG "$USERNAME" 2>/dev/null || true)"

if [[ " $DGROUPS " == *" docker "* ]]; then
	flag "you are in the docker group, which is root equivalent"
	flag "remove it with: sudo gpasswd -d $USERNAME docker"
else
	note "not in the docker group, use sudo docker or Portainer"
fi


## Ownership

	# Ai - containers write bind mounted files as root unless told otherwise
	#      that leaves files you cannot delete from Dolphin
UID_GID="$(id -u "$USERNAME"):$(id -g "$USERNAME")"

save_cfg CONTAINER_UID "$UID_GID"

note "containers will run as $UID_GID so your files stay yours"



#    Gpu


section "Gpu"

if [[ "${HAS_NVIDIA:-no}" == yes ]]; then

	pac nvidia-container-toolkit

		# Ai - cdi is the current path, the old runtime hook is legacy
		#      this spec has to be regenerated after every driver update
		#      Docker restarts only when one of the files changed, a restart
		#      stops every container that is running
	gpu_files() { $SUDO cat /etc/docker/daemon.json /etc/nvidia-container-runtime/config.toml /etc/cdi/nvidia.yaml 2> /dev/null | sha256sum; }
	GPU_BEFORE="$(gpu_files || true)"
	run "configure runtime" $SUDO nvidia-ctk runtime configure --runtime=docker
	run "set cdi mode"      $SUDO nvidia-ctk config --in-place --set nvidia-container-runtime.mode=cdi

	$SUDO mkdir -p /etc/cdi
	run "generate cdi spec" $SUDO nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml

	if [[ "$(gpu_files || true)" == "$GPU_BEFORE" ]]; then
		note "nothing changed for the graphics card, Docker keeps running"
	else
		run "restart docker" $SUDO systemctl restart docker
	fi

		# Ai - regenerate automatically so a driver update does not silently
		#      break every gpu container
	$SUDO mkdir -p /etc/pacman.d/hooks

	$SUDO tee /etc/pacman.d/hooks/99-nvidia-cdi.hook > /dev/null << 'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = nvidia-open-dkms
Target = nvidia-utils

[Action]
Description = Regenerating the NVIDIA CDI spec...
When = PostTransaction
Exec = /usr/bin/nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml
EOF

	note "gpu containers use: --device nvidia.com/gpu=all"
else
	note "no NVIDIA card, skipping container gpu setup"
fi



#    Firewall


section "Firewall"

	# Ai - docker writes its own iptables chains and walks straight past ufw
	#      a published port is reachable even when ufw says it is denied
	#      ufw-docker adds the missing filter block
	#      the stacks below also bind to 127.0.0.1 so nothing is exposed twice

	# Ai - it runs as admin, so it is pinned: the commit it is taken from, and
	#      its fingerprint, checked before it goes anywhere near /usr/local/bin
	#      020a869 of 12 May 2026, the newest on 20 December 2026; it used to
	#      come from whatever master held that day
UFWD_COMMIT=020a8699f95592561f254d8d4ad1bb40d401dfc7
UFWD_SHA=643e56b080567c567b4aa28650196849b2a2da5dd0473fd3e5216b0886035ab0

if [[ -x /usr/local/bin/ufw-docker ]] \
	&& printf '%s  %s\n' "$UFWD_SHA" /usr/local/bin/ufw-docker | sha256sum -c --quiet 2> /dev/null; then
	note "ufw-docker already installed, the approved one"
else
	UFWD_TMP="$(mktemp)"
	run "fetch ufw-docker" limited download ufw-docker \
		curl -fsSL "${CURL_LIMITS[@]}" -o "$UFWD_TMP" \
		"https://raw.githubusercontent.com/chaifeng/ufw-docker/$UFWD_COMMIT/ufw-docker"
	run "check ufw-docker" sh -c "printf '%s  %s\n' '$UFWD_SHA' '$UFWD_TMP' | sha256sum -c --quiet"
	run "install ufw-docker" $SUDO install -m 755 "$UFWD_TMP" /usr/local/bin/ufw-docker
	rm -f "$UFWD_TMP"
fi

if $SUDO grep -q 'ufw-docker' /etc/ufw/after.rules 2>/dev/null; then
	note "ufw after.rules already patched"
else
	$SUDO cp /etc/ufw/after.rules /etc/ufw/after.rules.bak-docker
	soft "patch ufw rules" $SUDO /usr/local/bin/ufw-docker install
	soft "reload ufw"      $SUDO ufw reload
fi



#    Stacks


section "Stacks"


## Helpers

	# Ai - one service failing no longer stops the ones after it
	#      each failure is named with its reason, read out of the log, and the
	#      stage still ends unfinished, so rebuild --retry comes back to it
	#      Docker Hub limits downloads per address when you are not logged in,
	#      and a VPN address is shared by many people, so hitting that limit
	#      gets one automatic retry through a different Mullvad server

STACK_FAILS=0

mullvad_connected() {
	local st
	st="$(capture $SUDO mullvad status)"
	contains "$st" "Connected"
}

pull_reason() {
	local tail
	tail="$(tail -n 40 "$LOG" 2>/dev/null || true)"

	if contains "$tail" "toomanyrequests"; then
		printf 'Docker Hub download limit reached for this VPN address'
	elif contains "$tail" "manifest unknown" || contains "$tail" "not found: manifest"; then
		printf 'the image name or tag no longer exists'
	elif contains "$tail" "no such host" || contains "$tail" "i/o timeout" \
		|| contains "$tail" "TLS handshake timeout" || contains "$tail" "connection reset"; then
		printf 'could not reach the image registry'
	elif contains "$tail" "port is already allocated" || contains "$tail" "address already in use"; then
		printf 'its port is already taken by something else'
	elif contains "$tail" "invalid IP address"; then
		printf 'a bind address in its .env is not a real address'
	else
		printf 'the reason is in %s' "$LOG"
	fi
}

	# Ai - downloads, with the one retry described above
pull_images() {
	local name=$1; shift

		# Ai - one try under the ceiling: trying again does not lift a
		#      Docker Hub limit, switching the VPN server below does
	LIMIT_TRIES=1 run "download $name" limited pull "$name" "$@" && return 0

	contains "$(pull_reason)" "download limit" || return 1

	note "Docker Hub limit on this VPN address, switching server, trying once more"
	soft "switch VPN server" $SUDO mullvad reconnect
	sleep 5
	wait_for 60 mullvad_connected || true
	wait_for 30 resolves || true

	LIMIT_TRIES=1 run "download $name again" limited pull "$name" "$@"
}

stack_failed() {
	flag "$1 did not start: $(pull_reason)"
	STACK_FAILS=$(( STACK_FAILS + 1 ))
	WHY=""
}

	# Ai - everything after the name is handed to docker compose as is
stack_up() {
	local name=$1; shift

	if ! pull_images "$name" $SUDO docker compose "$@" pull; then
		stack_failed "$name"
		return 0
	fi

	if ! run "start $name" $SUDO docker compose "$@" up -d; then
		stack_failed "$name"
	fi
	return 0
}

	# Ai - the tailnet address is added as a second compose file, only when there
	#      is one, the single file used to list 127.0.0.1 twice when there was not
	#      COMPOSE_FILE in .env makes a plain docker compose in that folder pick up
	#      the same files the script used
compose_files() {
	local dir=$1 var=$2 ip

	sed -i "/^$var=/d; /^COMPOSE_FILE=/d" "$dir/.env"

	FILES=(-f "$dir/compose.yaml")

	if ip="$(tailnet_ip)"; then
		printf '%s=%s\n' "$var" "$ip" >> "$dir/.env"
		printf 'COMPOSE_FILE=compose.yaml:tailnet.yaml\n' >> "$dir/.env"
		FILES+=(-f "$dir/tailnet.yaml")
		TS_IP="$ip"
		return 0
	fi

	TS_IP=""
	return 1
}


## Copy

$SUDO mkdir -p "$STACKS_DIR"

	# Ai - the repo keeps every stack flat in one folder, so GitHub takes them in
	#      one upload: invidious.yaml, invidious-tailnet.yaml, and so on
	#      Docker needs a folder per service, so they are laid out here:
	#      name.yaml becomes name/compose.yaml, name-tailnet.yaml name/tailnet.yaml
for f in "$STACKS_SRC"/*.yaml; do
	base="$(basename "$f" .yaml)"

	case "$base" in
		*-tailnet) name="${base%-tailnet}"; dest="tailnet.yaml" ;;
		*)         name="$base";            dest="compose.yaml" ;;
	esac

	$SUDO mkdir -p "$STACKS_DIR/$name"
	$SUDO cp "$f" "$STACKS_DIR/$name/$dest"
done

$SUDO chown -R "$USERNAME:$USERNAME" /srv/rebuild

ln -sfn "$STACKS_DIR" "$HOME/firelink/stacks"

	# Ai - the old service passwords, the databases kept on @docker only open
	#      with them, a stack only makes new ones when it has none
if stashed stacks; then
	for f in $($SUDO ls "$STASH/stacks"); do
		name="${f%.env}"
		[[ -d "$STACKS_DIR/$name" && ! -f "$STACKS_DIR/$name/.env" ]] || continue
		$SUDO install -o "$USERNAME" -g "$USERNAME" -m 600 "$STASH/stacks/$f" "$STACKS_DIR/$name/.env"
		note "$name secrets put back from the stash"
	done
fi

	# Ai - nothing on Docker starts itself at boot, every compose file says
	#      restart: "no", so a service runs only while you want it to
	#      this is the command that starts and stops them by name
$SUDO install -m 755 "$SCRIPTS/stack.sh" /usr/local/bin/stack

## Invidious

	# Ai - a local youtube backend for freetube
	#      freetube can only talk to invidious, not piped, so this is the one
	#      the companion key must be exactly 16 characters or invidious refuses

if contains "$WANT" "invidious"; then

	IV="$STACKS_DIR/invidious"

	if [[ -f "$IV/.env" ]]; then
		note "invidious secrets already set"
	else
		{
			printf 'DB_PASSWORD=%s\n'   "$(openssl rand -hex 16)"
			printf 'COMPANION_KEY=%s\n' "$(openssl rand -hex 8)"
			printf 'HMAC_KEY=%s\n'      "$(openssl rand -hex 16)"
		} > "$IV/.env"
		chmod 600 "$IV/.env"
	fi

	if compose_files "$IV" BIND_INVIDIOUS; then
		note "invidious will also listen on $TS_IP"
	else
		note "no tailnet, invidious listens on this machine only"
	fi

	stack_up invidious "${FILES[@]}" --env-file "$IV/.env"

	if ip link show tailscale0 &> /dev/null; then
		soft "invidious on tailnet" $SUDO ufw allow in on tailscale0 to any port 3000 proto tcp
	fi

	note "invidious at http://127.0.0.1:3000"
	[[ -n "$TS_IP" ]] && note "and at http://$TS_IP:3000 from your other devices"
	note "point FreeTube at it: Settings, General, Current Invidious Instance"
fi


## Jellyfin

	# Ai - a library for the shows you study frame by frame
	#      the server is the container, the player is not: jellyfin-mpv-shim
	#      needs your screen, your sound and your keyboard, so it stays a desktop
	#      app
	#      media is mounted read only, nothing in here can change your files

if contains "$WANT" "jellyfin"; then

	JF="$STACKS_DIR/jellyfin"
	MEDIA_DIR="${MEDIA_DIR:-$HOME/Videos}"

	mkdir -p "$MEDIA_DIR"
	$SUDO mkdir -p "$JF/config" "$JF/cache"
	$SUDO chown -R "$USERNAME:$USERNAME" "$JF"

	{
		printf 'WANTED_UID=%s\n' "$(id -u "$USERNAME")"
		printf 'WANTED_GID=%s\n' "$(id -g "$USERNAME")"
		printf 'MEDIA_DIR=%s\n'  "$MEDIA_DIR"
	} > "$JF/.env"

	save_cfg MEDIA_DIR "$MEDIA_DIR"

	stack_up jellyfin -f "$JF/compose.yaml" --env-file "$JF/.env"

	note "jellyfin at http://127.0.0.1:8096, media from $MEDIA_DIR"
	todo "Open http://127.0.0.1:8096 and finish the Jellyfin setup wizard.
Add a library at /media, which is $MEDIA_DIR on this PC.
If the page does not load first:  stack up jellyfin"
fi


## Portainer

if contains "$WANT" "portainer"; then

		# Ai - capture then match, same SIGPIPE reason as everywhere else
	NAMES="$(capture $SUDO docker ps -a --format '{{.Names}}')"

	if contains "$NAMES" "portainer"; then
		note "portainer already exists"
			# Ai - one made before v7.2 still carries its old restart policy, and
			#      docker update changes that in place, nothing is recreated
		soft "portainer off at boot" $SUDO docker update --restart no portainer

	elif ! pull_images portainer $SUDO docker pull "$PORTAINER_IMAGE"; then
		stack_failed portainer

	elif ! run "start portainer" $SUDO docker run -d \
		-p 127.0.0.1:9443:9443 \
		--name portainer \
		--restart no \
		-v /var/run/docker.sock:/var/run/docker.sock \
		-v portainer_data:/data \
		"$PORTAINER_IMAGE"; then
		stack_failed portainer

	else
			# Ai - deliberately loopback only
			#      Portainer controls every container on the machine, so it is the
			#      one thing not worth exposing even to your own tailnet
		note "portainer at https://127.0.0.1:9443, this PC only"
		todo "Run:  stack up portainer
Then open https://127.0.0.1:9443 and set the admin password.
It stops itself if no password is set within a few minutes."
	fi
fi



#    Verify


section "Verify"

check "docker on demand" systemctl is-active --quiet docker.socket
check "docker responds"  $SUDO docker info
	# Ai - you are deliberately NOT in the docker group, so this check could
	#      never pass, and its failure was the whole reason the stage exited 1
	#      the stacks were coming up fine
check "not in docker group" lacks '(^| )docker( |$)' id -nG "$USERNAME"
check "stacks copied"    test -d "$STACKS_DIR"
check "ufw-docker"       test -x /usr/local/bin/ufw-docker

if [[ "${HAS_NVIDIA:-no}" == yes ]]; then
	check "cdi spec"     test -f /etc/cdi/nvidia.yaml
	check "cdi hook"     test -f /etc/pacman.d/hooks/99-nvidia-cdi.hook
fi

shared_checks

	# Ai - exact names, so a helper container can never stand in for its service
container_up() {
	local names
	names="$(capture $SUDO docker ps --format '{{.Names}}')"
	[[ $'\n'"$names"$'\n' == *$'\n'"$1"$'\n'* ]]
}

	# Ai - a service that did not start keeps this stage unfinished, so
	#      rebuild --retry comes back to it once the reason is gone
check "chosen services started" test "$STACK_FAILS" -eq 0

if contains "$WANT" "invidious"; then
	check "invidious running"  container_up invidious
fi

	# Ai - portainer is not checked, it starts off and stops itself until you
	#      set a password, the todo above already tells you what to do

if contains "$WANT" "jellyfin"; then
	check "jellyfin running"   container_up jellyfin
fi

check "stack command"      test -x /usr/local/bin/stack

verify_done

stage_done



#    End


section "End"

shared_end
printf '  The Docker services do not start themselves at boot.\n'
printf '  Start what you need:\n\n'
printf '    stack list\n'
printf '    stack up NAME\n'
printf '    stack down NAME\n\n'
printf '  To update or repair them:  rebuild --only 70-docker\n\n'
printf '  Docker commands need sudo, on purpose.\n'
printf '  You are not in the docker group, it would be root without a password.\n\n'
