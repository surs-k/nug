# How busy the computer is, in numbers: one line of JSON a second, or each so many
# seconds ("every"). Started by core/Load.qml while something shows them, and gone with it.
# It reads a few small files that Linux keeps anyway, and starts nothing. Its first
# line says what there is (names, disks), the others are the numbers.
# What this computer does not tell is left out. No serial numbers, no addresses.
# DREAM_SYS and DREAM_PROC: other folders to read, to try out another computer.

@load "filefuncs"
@load "readdir"
@load "time"

function read(file,    v) { if ((getline v < file) < 0) return ""; close(file); return v }
function put(name, v) { out = out (out == "" ? "" : ",") "\"" name "\":" v }
function text(s) { gsub(/[\\"[:cntrl:]]/, "", s); return "\"" s "\"" }
function link(file,    s) { return stat(file, s) == 0 && s["type"] == "symlink" ? s["linkval"] : "" }
function last(path) { sub(/.*\//, "", path); return path }
function there(file,    s) { return stat(file, s) == 0 }

BEGIN {
	sys = ENVIRON["DREAM_SYS"]; if (sys == "") sys = "/sys"
	proc = ENVIRON["DREAM_PROC"]; if (proc == "") proc = "/proc"
	every = every > 0 ? every + 0 : 1
	sensors(); disks(); has()
	# what needs nothing to compare with is told at once, how busy it is a moment later
	early = 1; look(); print "{" out "}"; if (fflush()) exit
	early = 0; sleep(0.15)
	for (due = gettimeofday(); ; due += every) {
		look(); print "{" out "}"; if (fflush()) exit
		wait = due + every - gettimeofday()
		if (wait < 0.1 || wait > every) { due = gettimeofday(); wait = every }          # it was asleep, very busy, or the clock was set
		sleep(wait)
		if (++turn % 5 == 0 && disks()) has()
	}
}

# ---- what there is -------------------------------------------------------------
function has(    l, i, s) {
	out = ""
	while ((getline l < (proc "/cpuinfo")) > 0) if (l ~ /^model name/) { sub(/^[^:]*: */, "", l); break }
	close(proc "/cpuinfo")
	gsub(/\((R|TM|r|tm)\)|CPU|Processor|[0-9]+-Core|@.*|with Radeon.*/, "", l); gsub(/ +/, " ", l); gsub(/^ | $/, "", l)
	put("processor", text(l))
	if (nvidia) put("nvidia", "true")
	if (maker != "") put("card", text(maker))
	for (i = 1; i <= ndisk; i++) s = s (i > 1 ? "," : "") text(dname[i])
	put("disks", "[" s "]")
	print "{\"has\":{" out "}}"; fflush()
}

function sensors(    i, d, name, l) {
	for (i = 0; i < 40; i++) {
		d = sys "/class/hwmon/hwmon" i; name = read(d "/name")
		if (name ~ /^(coretemp|k10temp|zenpower|cpu_thermal)$/) heat = d "/temp1_input"
		else if (name == "acpitz" && spare == "") spare = d "/temp1_input"
	}
	if (heat == "") heat = spare
	d = sys "/class/powercap/intel-rapl:0"; if (read(d "/energy_uj") != "") watt = d "/energy_uj"
	for (i = 0; i < 8; i++) {
		d = sys "/class/drm/card" i; l = read(d "/device/vendor")
		if (l == "") continue
		if (l == "0x10de") { if (read(d "/device/power/runtime_status") != "suspended") nvidia = 1; continue }      # a sleeping one is not woken for this
		if (read(d "/device/gpu_busy_percent") != "") { busy = d "/device/gpu_busy_percent"; maker = "AMD" }
		else if (read(d "/gt/gt0/rc6_residency_ms") != "") { asleep = d "/gt/gt0/rc6_residency_ms"; clock = d "/gt/gt0/rps_act_freq_mhz"; maker = "Intel" }
		else if (read(d "/device/tile0/gt0/gtidle/idle_residency_ms") != "") { asleep = d "/device/tile0/gt0/gtidle/idle_residency_ms"; clock = d "/device/tile0/gt0/freq0/act_freq"; maker = "Intel" }
	}
	if (nvidia) busy = asleep = clock = maker = ""         # the card draws; the small one in the processor would only mix up the numbers
}

# every real disk that is in use, by name; true when that changed
function disks(    l, f, all, at, i, dev, from, where, by, name) {
	while ((getline l < (proc "/self/mounts")) > 0) if (l ~ /^\/dev\// && l !~ /^\/dev\/(loop|sr|zram)/) all = all l "\n"
	close(proc "/self/mounts")
	if (all == mounted) return 0
	mounted = all; ndisk = 0; delete dname; delete ddev; delete dplace; delete dheat; delete hot
	while ((getline l < "/dev/disk/by-label") > 0) { split(l, f, "/"); if (f[2] !~ /^\./) by[last(link("/dev/disk/by-label/" f[2]))] = plain(f[2]) }
	close("/dev/disk/by-label")
	for (i = split(all, at, "\n"); i > 0; i--) {                      # backwards: what was mounted first gives the name
		split(at[i], f, " "); where = plain(f[2])
		if (at[i] == "" || where ~ /^\/(boot|efi|snap|var\/lib\/flatpak)(\/|$)/) continue
		dev = last(link(f[1]) ? link(f[1]) : f[1])
		if (!(dev in from) || where == "/" || (from[dev] != "/" && length(where) < length(from[dev]))) from[dev] = where
	}
	for (dev in from) {
		where = from[dev]; name = where == "/" ? "System" : dev in by ? by[dev] : where == "/home" ? "Home" : last(where)
		i = ++ndisk; ddev[i] = dev; dplace[i] = where
		dname[i] = toupper(substr(name, 1, 1)) substr(name, 2)
		dheat[i] = thermometer(dev)
	}
	# the system first, those you plug in last
	for (i = 1; i <= ndisk; i++) for (l = i; l > 1 && rank(l) < rank(l - 1); l--) { swap(dname, l); swap(ddev, l); swap(dplace, l); swap(dheat, l) }
	return 1
}
function rank(i) { return (dplace[i] == "/" ? 0 : dplace[i] ~ /^\/(mnt|run|media)\// ? 2 : 1) dname[i] }
function swap(a, i,    t) { t = a[i]; a[i] = a[i - 1]; a[i - 1] = t }
function plain(s,    m) { gsub(/\\x20/, " ", s); while (match(s, /\\[0-7][0-7][0-7]/)) s = substr(s, 1, RSTART - 1) sprintf("%c", strtonum("0" substr(s, RSTART + 1, 3))) substr(s, RSTART + 4); return s }
# from a volume to the disk it lies on, and to its thermometer. One that turns is left asleep.
function thermometer(dev,    b, l, f, n, d) {
	b = sys "/class/block/"
	for (n = 0; n < 5; n++) {
		l = first(b dev "/slaves", "."); if (l == "") break
		dev = l
	}
	if (there(b dev "/partition")) { l = link(b dev); sub(/\/[^\/]*$/, "", l); dev = last(l) }
	if (read(b dev "/queue/rotational") == "1") return ""
	d = first(b dev "/device", "^hwmon"); if (d == "") return ""
	d = b dev "/device/" d; if (d ~ /\/hwmon$/) d = d "/" first(d, "^hwmon")
	return read(d "/temp1_input") == "" ? "" : d "/temp1_input"
}
function first(dir, like,    l, f, got) { while ((getline l < dir) > 0) { split(l, f, "/"); if (got == "" && f[2] !~ /^\./ && f[2] ~ like) got = f[2] } close(dir); return got }

# ---- the numbers -----------------------------------------------------------------
function look(    now, dt, l, f, i, n, v, total, idle, all, s, top, topper, m, rx, tx, io, d) {
	out = ""; now = gettimeofday(); dt = now - before; before = now; if (dt <= 0) dt = every

	# the whole processor, and each core
	n = 0
	while ((getline l < (proc "/stat")) > 0 && l ~ /^cpu/) {
		split(l, f, / +/)
		total = f[2] + f[3] + f[4] + f[5] + f[6] + f[7] + f[8] + f[9]; idle = f[5] + f[6]
		all = total - total0[f[1]]; v = all > 0 ? 1 - (idle - idle0[f[1]]) / all : 0
		if (v < 0) v = 0; if (v > 1) v = 1
		total0[f[1]] = total; idle0[f[1]] = idle
		if (early) continue
		if (f[1] == "cpu") put("cpu", sprintf("%.4f", v))
		else { s = s (n++ ? "," : "") sprintf("%.2f", v); if (v >= topper) { topper = v; top = substr(f[1], 4) } }
	}
	close(proc "/stat")
	if (!early) put("cores", "[" s "]")
	if ((v = read(sys "/devices/system/cpu/cpu" top "/cpufreq/scaling_cur_freq")) != "") put("ghz", sprintf("%.1f", v / 1e6))        # of the busiest one
	if (heat != "" && (v = read(heat)) != "") put("heat", sprintf("%.0f", v / 1000))
	if (watt != "") { v = read(watt); if (!early && v > watt0 && watt0 > 0) put("watt", sprintf("%.1f", (v - watt0) / 1e6 / dt)); watt0 = v }

	while ((getline l < (proc "/meminfo")) > 0) { split(l, f, / +/); m[f[1]] = f[2]; if (f[1] == "SwapFree:") break }
	close(proc "/meminfo")
	put("mem", m["MemTotal:"] - m["MemAvailable:"]); put("memAll", m["MemTotal:"])
	put("memKept", (v = m["MemAvailable:"] - m["MemFree:"]) > 0 ? v : 0)
	if (m["SwapTotal:"] > 0) { put("swap", m["SwapTotal:"] - m["SwapFree:"]); put("swapAll", m["SwapTotal:"]) }

	if (busy != "") put("gpu", sprintf("%.2f", read(busy) / 100))
	else if (asleep != "") { v = read(asleep); if (!early) { l = 1 - (v - asleep0) / 1000 / dt; put("gpu", sprintf("%.3f", l < 0 ? 0 : l > 1 ? 1 : l)) } asleep0 = v }
	if (clock != "" && (v = read(clock)) > 0) put("gpuGhz", sprintf("%.1f", v / 1000))

	# only what goes through a real plug or antenna: a tunnel, a virtual machine and a container pass there too
	while ((getline l < (proc "/net/dev")) > 0) if ((i = index(l, ":"))) {
		n = substr(l, 1, i - 1); gsub(/ /, "", n)
		if (!(n in real)) real[n] = there(sys "/class/net/" n "/device")
		if (real[n]) { split(substr(l, i + 1), f, " "); rx += f[1]; tx += f[9]; io = 1 }
	}
	close(proc "/net/dev")
	if (io) {
		if (!early && rx >= rx0 && tx >= tx0) { put("down", sprintf("%.0f", (rx - rx0) / dt)); put("up", sprintf("%.0f", (tx - tx0) / dt)) }
		put("downAll", sprintf("%.0f", rx)); put("upAll", sprintf("%.0f", tx)); rx0 = rx; tx0 = tx
	}

	while ((getline l < (proc "/diskstats")) > 0) { split(l, f, " "); d[f[3]] = f[6] " " f[10] }
	close(proc "/diskstats")
	s = ""
	for (i = 1; i <= ndisk; i++) {
		split(d[ddev[i]], f, " ")
		if (turn % 5 == 0 || !(i in room)) { delete m; if (statvfs(dplace[i], m) == 0) room[i] = sprintf("%.0f,%.0f", m["bavail"] * m["frsize"], m["blocks"] * m["frsize"]); if (dheat[i] != "") hot[i] = sprintf("%.0f", read(dheat[i]) / 1000) }
		s = s (i > 1 ? "," : "") sprintf("[%.0f,%.0f,%s,%s]", !early && f[1] >= dr[i] ? (f[1] - dr[i]) * 512 / dt : 0, !early && f[2] >= dw[i] ? (f[2] - dw[i]) * 512 / dt : 0, i in room ? room[i] : "0,0", i in hot ? hot[i] : "null")
		dr[i] = f[1]; dw[i] = f[2]
	}
	put("disks", "[" s "]")
	put("on", sprintf("%.0f", read(proc "/uptime")))
}
