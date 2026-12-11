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
	all|ALL)   WANT="searxng,portainer,invidious,comfyui,jellyfin" ;;
	none|NONE) WANT="" ;;
esac

note "services: ${WANT:-none}"

	# Ai - Docker runs as root, so it is only the fallback now, your call
	#      10 December: it comes in only for a service that has no rootless
	#      setup yet; search has one
NEED_DOCKER=no
for s in portainer invidious comfyui jellyfin; do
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
svc_ctl() { as_svc systemctl --user "$@"; }

	# Ai - is the doorbell up, without ringing it
sx_listening() { contains "$(capture ss -Hltn 'sport = :8080')" '127.0.0.1:8080'; }

	# Ai - ringing it: this starts search, and it stops again when unused
sx_opens() { curl -fsS -o /dev/null --max-time 180 http://127.0.0.1:8080/healthz; }

svc_bus() { $SUDO test -S "/run/user/$SVC_UID/bus"; }

if contains "$WANT" "searxng"; then


## Account

	pac podman crun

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

	soft "download search" limited pull search "${SVC_RUN[@]}" podman pull "$SX_IMAGE"

	run "load selfhost's services" svc_ctl daemon-reload
		# Ai - a doorbell that gave up on an earlier failure listens again
	soft "clear old failures" svc_ctl reset-failed
	run "doorbell and daily update on" svc_ctl enable selfhost-update.timer searxng-proxy.socket
		# Ai - a rerun picks up a changed doorbell or timer
	run "restart the doorbell" svc_ctl restart searxng-proxy.socket
	run "restart the daily update" svc_ctl restart selfhost-update.timer

	if ip link show tailscale0 &> /dev/null; then
		soft "search on tailnet" $SUDO ufw allow in on tailscale0 to any port 8080 proto tcp
	fi

	note "search at http://127.0.0.1:8080, it starts when you open it"
	[[ -n "$TS_IP" ]] && note "and at http://$TS_IP:8080 from your other devices"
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

run "enable docker" $SUDO systemctl enable --now docker.service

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
	#      that leaves your ComfyUI models and outputs undeletable from Dolphin
UID_GID="$(id -u "$USERNAME"):$(id -g "$USERNAME")"

save_cfg CONTAINER_UID "$UID_GID"

note "containers will run as $UID_GID so your files stay yours"



#    Gpu


section "Gpu"

if [[ "${HAS_NVIDIA:-no}" == yes ]]; then

	pac nvidia-container-toolkit

		# Ai - cdi is the current path, the old runtime hook is legacy
		#      this spec has to be regenerated after every driver update
	run "configure runtime" $SUDO nvidia-ctk runtime configure --runtime=docker
	run "set cdi mode"      $SUDO nvidia-ctk config --in-place --set nvidia-container-runtime.mode=cdi

	$SUDO mkdir -p /etc/cdi
	run "generate cdi spec" $SUDO nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml

	run "restart docker" $SUDO systemctl restart docker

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

if [[ -x /usr/local/bin/ufw-docker ]]; then
	note "ufw-docker already installed"
else
	run "fetch ufw-docker" limited download ufw-docker \
		$SUDO curl -fsSL "${CURL_LIMITS[@]}" -o /usr/local/bin/ufw-docker \
		https://raw.githubusercontent.com/chaifeng/ufw-docker/master/ufw-docker
	$SUDO chmod 755 /usr/local/bin/ufw-docker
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
	note "point FreeTube at it, see Guides/Selfhost.md"
fi


## Comfyui

if contains "$WANT" "comfyui" && [[ "${HAS_NVIDIA:-no}" != yes ]]; then
	note "skipping comfyui, it needs a GPU and this machine has none"

elif contains "$WANT" "comfyui"; then

	CU="$STACKS_DIR/comfyui"

	$SUDO mkdir -p /home/ai/comfyui/run /home/ai/comfyui/basedir
	$SUDO chown -R "$USERNAME:$USERNAME" /home/ai/comfyui

		# Ai - the image honours these, so models and outputs come out owned by
		#      you instead of root
	{
		printf 'WANTED_UID=%s\n' "$(id -u "$USERNAME")"
		printf 'WANTED_GID=%s\n' "$(id -g "$USERNAME")"
	} > "$CU/.env"

		# Ai - loopback only, you reach it through Sunshine from the laptop
	stack_up comfyui -f "$CU/compose.yaml" --env-file "$CU/.env"

	note "comfyui at http://127.0.0.1:8188, reach it via Sunshine"
fi


## Jellyfin

	# Ai - a library for the shows you study frame by frame
	#      the server is the container, the player is not: jellyfin-mpv-shim
	#      needs your screen, your sound and your keyboard, so it stays a desktop
	#      app, see Guides/Selfhost.md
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

	elif ! pull_images portainer $SUDO docker pull portainer/portainer-ce:latest; then
		stack_failed portainer

	elif ! run "start portainer" $SUDO docker run -d \
		-p 127.0.0.1:9443:9443 \
		--name portainer \
		--restart no \
		-v /var/run/docker.sock:/var/run/docker.sock \
		-v portainer_data:/data \
		portainer/portainer-ce:latest; then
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

check "docker active"    systemctl is-active --quiet docker
check "docker responds"  $SUDO docker info
	# Ai - you are deliberately NOT in the docker group, so this check could
	#      never pass, and its failure was the whole reason the stage exited 1
	#      the stacks were coming up fine
check "not in docker group" sh -c "id -nG $USERNAME > /tmp/_dg; ! grep -qw docker /tmp/_dg"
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
printf '  Read Guides/Selfhost.md for update and repair.\n\n'
printf '  Docker commands need sudo, on purpose.\n'
printf '  You are not in the docker group, it would be root without a password.\n\n'
