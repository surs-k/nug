#!/usr/bin/env bats
	# Ai - the throwaway computer, with stand-ins for libvirt, the viewer and the
	#      disc maker: what matters is that nothing of yours stays behind

setup() {
	T="$BATS_TEST_TMPDIR"
	mkdir -p "$T/bin" "$T/place" "$T/in/a" "$T/in/b" "$T/tmp"
	export TMPDIR="$T/tmp" T
	sed "s|^PLACE=.*|PLACE=$T/place|" "$BATS_TEST_DIRNAME/../scripts/throwaway.sh" > "$T/throwaway"
	touch "$(PLACE="$T/place" bash -c "$(grep -E '^(NAME|PLACE|URL|ISO)=' "$T/throwaway"); echo \"\$ISO\"")"
		# Ai - virsh answers as the real one does: what failed first, why after it
	cat > "$T/bin/virsh" <<'S'
#!/bin/bash
stat -c %a "$T"/place/files-*.iso > "$T/mode" 2> /dev/null
read -r _
case "$(cat "$T/answer" 2> /dev/null)" in
	denied) printf 'error: failed to connect to the hypervisor\nerror: authentication unavailable: no polkit agent\n' ;;
	broken) printf 'error: Failed to create domain from x\nerror: no space for it\n' ;;
	*)      echo "Domain 'throwaway' created from x" ;;
esac
[[ -e "$T/short" ]] || exec cat > /dev/null
S
	cat > "$T/bin/virt-viewer" <<'S'
#!/bin/sh
echo seen >> "$T/viewer"; sleep "$(cat "$T/open" 2> /dev/null || echo 0)"
S
	cat > "$T/bin/xorrisofs" <<'S'
#!/bin/bash
while (( $# )); do [[ "$1" == -o ]] && { out=$2; shift; }; [[ "$1" == *=* ]] && echo "$1" >> "$T/put"; shift; done
echo disc > "$out"
S
	# shellcheck disable=SC2016  # the stand-in expands it itself
	printf '#!/bin/sh\necho "$@" >> "$T/said"\n' > "$T/bin/notify-send"
	chmod +x "$T/bin"/* "$T/throwaway"
	PATH="$T/bin:$PATH"
	echo one > "$T/in/a/same.txt"; echo two > "$T/in/b/same.txt"
}

clean() { ! compgen -G "$T/place/*files-*" > /dev/null && [ -z "$(ls -A "$T/tmp")" ]; }

@test "closing it takes your files' disc and its work folder away" {
	run "$T/throwaway" "$T/in/a/same.txt"
	[ "$status" -eq 0 ]
	[ -s "$T/viewer" ]
	clean
}

@test "also when libvirt's side ends first" {
	touch "$T/short"
	run "$T/throwaway" "$T/in/a/same.txt"
	[[ "$output" != *unbound* && "$output" != *"not set"* ]]
	clean
}

@test "the disc can be read by nobody else, and two files of one name both fit" {
	run "$T/throwaway" "$T/in/a/same.txt" "$T/in/b/same.txt"
	[ "$(cat "$T/mode")" = 600 ]
	[ "$(cut -d= -f1 "$T/put" | sort -u | wc -l)" -eq 2 ]
}

@test "a start while it is open is refused, and leaves the open one's disc alone" {
	echo 3 > "$T/open"
	"$T/throwaway" "$T/in/a/same.txt" 3>&- > /dev/null 2>&1 &
	sleep 1
	run "$T/throwaway"
	[ "$status" -ne 0 ]
	[[ "$output$(cat "$T/said" 2> /dev/null)" == *"open already"* ]]
	compgen -G "$T/place/*files-*" > /dev/null
	wait
	clean
}

@test "it says why it did not start" {
	echo denied > "$T/answer"
	run "$T/throwaway"
	[[ "$output$(cat "$T/said" 2> /dev/null)" == *"admin password"* ]]
	echo broken > "$T/answer"
	run "$T/throwaway"
	[[ "$output$(cat "$T/said")" == *"no space for it"* ]]
	clean
}
