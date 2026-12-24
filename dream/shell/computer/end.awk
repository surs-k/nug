# Ends one program, or watches it end. Started by computer/Goodbye.qml.
#   watch PID BORN          four times a second a word: idle, busy or unsure; it stops when the program is gone
#   term  PID BORN OTHERS   asks the program and everything it started to end
#   kill  PID BORN OTHERS   ends all of that at once
# BORN is the start time: a number that belongs to another program by now is left alone.
# OTHERS: numbers of programs it started that count by themselves, such as a game; they stay.
# Only your own programs, and never a part of the desktop.

@load "readdir"
@load "time"

function read(file,    v) { if ((getline v < file) < 0) return ""; close(file); return v }
function stat(p,    l, n) { if ((l = read("/proc/" p "/stat")) == "") return 0; n = index(l, ") "); com = substr(l, index(l, "(") + 1, n - index(l, "(") - 1); $0 = substr(l, n + 2); return 1 }
function mine(p,    l, f, u) { while ((getline l < ("/proc/" p "/status")) > 0) if (l ~ /^Uid:/) { split(l, f, /[ \t]+/); u = f[2]; break } close("/proc/" p "/status"); return u == PROCINFO["uid"] "" }

BEGIN {
	what = ARGV[1]; pid = ARGV[2] + 0; born = ARGV[3]; n = split(ARGV[4], o, ","); for (; n; n--) other[o[n]] = 1
	n = split("systemd (sd-pam) init Hyprland start-hyprland uwsm qs quickshell .quickshell-wra Xwayland pipewire wireplumber pipewire-pulse dbus-daemon dbus-broker dbus-broker-lau sddm sddm-helper login xdg-desktop-por xdg-document-po xdg-permission- hyprpolkitagent hypridle hyprlock", o, " "); for (; n; n--) keep[o[n]] = 1
	if (pid < 2 || !stat(pid) || $20 != born) exit 0
	if ((com in keep) || !mine(pid)) exit 3
	if (what == "watch") watch(); else if (what == "term" || what == "kill") end()
}

# A program that waits for you sleeps in poll or epoll. One that is stuck works on and on,
# is stopped, or sleeps somewhere else. Where it sleeps is not always told: then "unsure".
function watch(    s, w) {
	while (stat(pid) && $20 == born && $1 != "Z" && $1 != "X") {
		s = $1; w = read("/proc/" pid "/wchan")
		print s == "S" && w ~ /poll/ ? "idle" : s ~ /[RDTt]/ || w ~ /nanosleep/ ? "busy" : "unsure"
		if (fflush()) exit
		sleep(0.25)
	}
}

# all it started, and what those started; each is looked at again right before
function tree(    l, f, p, par, more, list) {
	delete part; part[pid] = 1
	while ((getline l < "/proc") > 0) { split(l, f, "/"); if (f[2] ~ /^[0-9]+$/ && stat(f[2])) { par[f[2]] = $2; name[f[2]] = com } }
	close("/proc")
	do { more = 0; for (p in par) if (!(p in part) && (par[p] in part) && !(p in other) && !(name[p] in keep)) { part[p] = 1; more = 1 } } while (more)
	for (p in part) if (p + 0 > 1 && mine(p)) list = list " " p
	return list
}
function end(    l, was, i) {
	if (what == "term") { system("kill -TERM" tree() " 2>/dev/null"); return }
	# held still first, so none of them can start another one meanwhile
	for (i = 0; i < 5 && (l = tree()) != was; i++) { system("kill -STOP" l " 2>/dev/null"); was = l }
	system("kill -KILL" l " 2>/dev/null")
}
