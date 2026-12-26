# What runs, counted as programs: one line of JSON every two seconds. Started by
# computer/Running.qml while programs are shown, and gone with it.
# A program is a process with everything it started, up to a shell, a terminal or the
# desktop. Its name only, never what it was started with.
# Each program is a list:
#   [number, start time, name, name of its heaviest part, name of its place, share of
#    the processor, memory in kB, kind, the program that started it, all its numbers,
#    share of the graphics card, what it holds of the card's own memory in kB]
# kind: 0 yours   1 yours, but a service or a part of the desktop   2 not yours
# Linux itself holds what is used and no program has: so all of it adds up to "used".
# "The program that started it" is negative when it has let go of that one since.
# card=1: the graphics card is one that Linux itself keeps the books of (Intel, AMD).

@load "filefuncs"
@load "readdir"
@load "time"

function read(file,    v) { if ((getline v < file) < 0) return ""; close(file); return v }
function text(s) { gsub(/[\\"[:cntrl:]]/, "", s); return "\"" s "\"" }
function words(s, into,    w, n) { n = split(s, w, " "); while (n) into[w[n--]] = 1 }

BEGIN {
	proc = ENVIRON["DREAM_PROC"]; if (proc == "") proc = "/proc"
	me = PROCINFO["uid"] + 0; self = PROCINFO["pid"] + 0
	# a program ends upwards here: what runs in a terminal counts by itself
	words("systemd init bash zsh fish sh dash nu tmux: tmux screen login sudo doas su sshd sshd-session kitty foot footclient alacritty ghostty konsole wezterm-gui gnome-terminal- reaper systemd-run", stop)
	# without these there is no desktop, no sound, or nobody logged in
	words("systemd (sd-pam) init Hyprland start-hyprland uwsm qs quickshell .quickshell-wra Xwayland pipewire wireplumber pipewire-pulse dbus-daemon dbus-broker dbus-broker-lau sddm sddm-helper login xdg-desktop-por xdg-document-po xdg-permission- hyprpolkitagent hypridle hyprlock hyprsunset wl-paste wl-clip-persist wluma", keep)
	for (w in keep) stop[w] = 1
	scan(); print line; fflush(); sleep(0.6)
	while (1) { scan(); print line; if (fflush()) exit; sleep(2) }
}

function scan(    l, f, i, n, pid, id, u, all, idle) {
	turn++
	split(read(proc "/stat"), f, / +/)
	all = f[2] + f[3] + f[4] + f[5] + f[6] + f[7] + f[8] + f[9]; idle = f[5] + f[6]
	at = gettimeofday(); dt = at - at0; at0 = at
	time = all - all0; rest = time - idle + idle0; all0 = all; idle0 = idle          # all there was, and what of it was used
	delete par; delete com; delete use; delete born; delete root; delete drew; delete has; delete known
	if (turn % 10 == 0) delete kernel
	while ((getline l < proc) > 0) {
		split(l, f, "/"); pid = f[2]
		if (pid !~ /^[0-9]+$/ || (pid in kernel) || (l = read(proc "/" pid "/stat")) == "") continue
		i = index(l, "("); n = index(l, ") ")
		com[pid] = substr(l, i + 1, n - i - 1); $0 = substr(l, n + 2)                      # only the fields asked for are looked up: much quicker than split()
		if ($2 == 2) { kernel[pid] = 1; delete com[pid]; continue }                   # a part of Linux itself: half of all there is
		par[pid] = $2; born[pid] = $20; u = $12 + $13; id = pid ":" $20
		use[pid] = id in was ? u - was[id] : 0; now[id] = u; rest -= use[pid]
		# its memory changes slowly
		if (!(id in ram) || (pid + turn) % 5 == 0) ram[id] = holds(pid)
		if (card) drawn(pid, id)
	}
	close(proc)
	delete was; for (id in now) was[id] = now[id]
	for (id in ram) if (!(id in now)) {
		if ((id in doors) && doors[id] ~ /[0-9]/) for (l in drew0) if (index(l, id SUBSEP) == 1) delete drew0[l]
		delete ram[id]; delete owner[id]; delete place[id]; delete doors[id]
	}
	delete now
	count()
}

# what it has for itself, in kB; what Linux moved out of the way is not in the memory
function holds(p,    l, i) {
	RS = "^$"; l = read(proc "/" p "/status"); RS = "\n"
	return (i = index(l, "RssAnon:")) ? substr(l, i + 8, 20) + 0 : 0
}
# how much of the card a program kept busy, and what it holds of the card's own memory:
# Linux tells it for every open connection to the card, in nanoseconds of work, or in
# beats of the clock. The same connection can be open twice; it counts by its number.
function drawn(p, id,    l, f, s, n, i, d, all, new, v, most, mem, cid, link) {
	if ((id in doors) && doors[id] == "-") return                          # it does not let anybody look
	if (!(id in doors) || (p + turn) % (doors[id] == "" ? 4 : 8) == 0) {   # which ones are open changes rarely
		if (owns(p) != me) { doors[id] = "-"; return }
		doors[id] = " "; d = proc "/" p "/fd"
		while ((getline l < d) > 0) {
			split(l, f, "/"); if (f[2] ~ /^\./) continue
			delete link; if (stat(d "/" f[2], link) == 0 && !("linkval" in link)) { doors[id] = "-"; break }
			if (link["linkval"] ~ /^\/dev\/dri\//) doors[id] = doors[id] " " f[2]
		}
		close(d); if (doors[id] == "-") return
		if (doors[id] == " ") doors[id] = ""
	}
	n = split(doors[id], all, " ")
	for (i = 1; i <= n; i++) {
		cid = ""; mem = 0; delete v; d = proc "/" p "/fdinfo/" all[i]
		while ((getline l < d) > 0) {
			if (l !~ /^drm-/) continue
			split(l, f, /:[ \t]*/)
			if (f[1] == "drm-client-id") cid = f[2]
			else if (f[1] ~ /^drm-(engine|cycles|total-cycles)-/ && f[1] !~ /-capacity-/) v[substr(f[1], 5)] = f[2] + 0
			else if (f[1] ~ /^drm-(memory|resident)-vram/) mem = f[2] + 0
		}
		close(d)
		if (cid == "" || (cid in known)) continue
		known[cid] = 1; has[p] += mem
		for (l in v) new[l] += v[l]
	}
	most = 0
	for (l in new) {
		if ((id, l) in drew0 && l !~ /^total/) {
			s = new[l] - drew0[id, l]
			s = l ~ /^cycles/ ? (new["total-" l] > drew0[id, "total-" l] ? s / (new["total-" l] - drew0[id, "total-" l]) : 0) : dt > 0 ? s / 1e9 / dt : 0
			if (s > most) most = s
		}
	}
	for (l in new) drew0[id, l] = new[l]
	if (most > 0) drew[p] = most > 1 ? 1 : most
}
# what is used of all the memory, in kB, as core/load.awk counts it
function used(    l, f, m) {
	while ((getline l < (proc "/meminfo")) > 0) { split(l, f, / +/); m[f[1]] = f[2]; if (f[1] == "MemAvailable:") break }
	close(proc "/meminfo"); return m["MemTotal:"] - m["MemAvailable:"]
}

# up to where a program goes
function top(p,    q, i, from) {
	from = p
	for (i = 0; i < 60; i++) { if (p in root) { p = root[p]; break } q = par[p]; if (!(q in com) || (com[q] in stop) || (com[p] in stop)) break; p = q }
	return root[from] = p
}

function count(    pid, p, w, own, uses, rams, most, heavy, all, first, s, unit, busy, held) {
	for (pid in com) {
		if (pid + 0 == self || par[pid] == self) continue
		p = top(pid); w = use[pid] * 1e6 + ram[pid ":" born[pid]] / 1e3
		uses[p] += use[pid]; rams[p] += ram[pid ":" born[pid]]; own += ram[pid ":" born[pid]]; busy[p] += drew[pid]; held[p] += has[pid]; all[p] = all[p] (all[p] == "" ? "" : ",") pid
		if (!(p in most) || w > most[p]) { most[p] = w; heavy[p] = com[pid] }
	}
	if (rest > 0) uses[2] += rest                                         # and what ended meanwhile
	if ((w = used() - own) > 0) { uses[2] += 0; rams[2] += w }
	for (p in uses) if (com[par[p]] == "systemd" && (unit = where(p)) ~ /^a:/ && (!(unit in first) || born[p] + 0 < born[first[unit]] + 0)) first[unit] = p
	for (p in uses) {
		unit = com[par[p]] == "systemd" ? where(p) : ""; w = unit in first ? first[unit] : p
		s = s (s == "" ? "" : ",") sprintf("[%d,%d,%s,%s,%s,%.4f,%d,%d,%d,[%s],%.4f,%d]", p, born[p], text(com[p]), text(heavy[p]), text(unit ~ /^a:/ ? substr(unit, 3) : ""), time > 0 ? uses[p] / time : 0, rams[p],
			p == 2 || owns(p) != me ? 2 : (com[p] in keep) || unit == "service" ? 1 : 0, w != p ? -w : par[p] in com ? top(par[p]) : 0, all[p], busy[p], held[p])
	}
	line = "{\"first\":" (turn == 1 ? "true" : "false") ",\"all\":[" s "]}"
}
function owns(p,    id, l, f) {
	id = p ":" born[p]; if (id in owner) return owner[id]
	owner[id] = -1
	while ((getline l < (proc "/" p "/status")) > 0) if (l ~ /^Uid:/) { split(l, f, /[ \t]+/); owner[id] = f[2] + 0; break }
	close(proc "/" p "/status"); return owner[id]
}
# the place systemd gave it: "a:name" for a program that was started as one, such as
# app-dream-NAME-123.scope or app-flatpak-NAME-123.scope; "service" for a service
function where(p,    id, g, m) {
	id = p ":" born[p]; if (id in place) return place[id]
	while ((getline g < (proc "/" p "/cgroup")) > 0) if (g ~ /^0::/) break          # Mullvad has a line of its own before it
	close(proc "/" p "/cgroup"); gsub(/\\x2d/, "-", g)
	return place[id] = match(g, /\/app-(dream-|flatpak-|gnome-|Hyprland-)?([^\/]+)-[0-9]+\.scope$/, m) || match(g, /\/app-(Hyprland-)?([^\/@]+)(@[^\/]*)?\.service$/, m) ? "a:" m[2] : g ~ /\.service$/ ? "service" : ""
}
