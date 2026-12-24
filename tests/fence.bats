#!/usr/bin/env bats

	# Ai - tests for two pieces of 85-connections.sh: the rules that keep
	#      hosted services out of the home network, and the line that lets the
	#      VPN's own packets past OpenSnitch; nothing is loaded anywhere
	#      both are taken out of the stage, which runs itself when loaded whole
	#
	#      run them:  bats tests

bats_require_minimum_version 1.5.0

setup() {
	HERE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	sed -n -e '/^fence_rules() {/,/^}/p' -e '/^hosting_uids() {/,/^}/p' \
		-e "/^OSFW_JQ='/,/'\$/p" "$HERE/scripts/85-connections.sh" > "$BATS_TEST_TMPDIR/fence.sh"
	# shellcheck source=/dev/null
	source "$BATS_TEST_TMPDIR/fence.sh"
	FW='{"SystemRules":[{"Chains":[
		{"Name":"output","Table":"filter","Rules":[]},
		{"Name":"output","Table":"mangle","Rules":[{"UUID":"icmp","Enabled":true}]}]}]}'
}


#    The home network fence


@test "hosting accounts are fenced by their numbers" {
	run -0 fence_rules "954, 953"
	[[ "$output" == *"meta skuid != { 954, 953 } return"* ]]
	[[ "$output" == *"192.168.0.0/16"* && "$output" == *"100.64.0.0/10"* ]]
}

@test "without a hosting account only Docker is fenced" {
	run -0 fence_rules ""
	[[ "$output" != *skuid* ]]
	[[ "$output" == *'iifname "docker0" jump docker_out'* ]]
	[ "$(tail -n 1 <<< "$output")" = '}' ]
}

@test "answers and name lookups come before the refusals" {
	fence_rules 954 > "$BATS_TEST_TMPDIR/r"
	est="$(grep -n 'established' "$BATS_TEST_TMPDIR/r" | cut -d: -f1)"
	dns="$(grep -n 'dport 53' "$BATS_TEST_TMPDIR/r" | cut -d: -f1)"
	no="$(grep -n 'reject' "$BATS_TEST_TMPDIR/r" | head -n 1 | cut -d: -f1)"
	(( est < no && dns < no ))
}

@test "only accounts that exist are listed" {
	# shellcheck disable=SC2329  # hosting_uids calls it
	id() { [[ "$2" == comfyui ]] && printf '953\n'; }
	run -0 hosting_uids
	[ "$output" = 953 ]
	id() { [[ "$2" == comfyui ]] && printf '953\n' || printf '954\n'; }
	run -0 hosting_uids
	[ "$output" = '954, 953' ]
}


#    The VPN past OpenSnitch


@test "the VPN's line goes into the outgoing chain, after what is there" {
	run -0 jq -c --arg id vpn "$OSFW_JQ" <<< "$FW"
	[ "$(jq -r '[.SystemRules[0].Chains[1].Rules[].UUID] | join(" ")' <<< "$output")" = 'icmp vpn' ]
	[ "$(jq '.SystemRules[0].Chains[0].Rules | length' <<< "$output")" = 0 ]
}

@test "a second run changes nothing" {
	once="$(jq --arg id vpn "$OSFW_JQ" <<< "$FW")"
	[ "$(jq --arg id vpn "$OSFW_JQ" <<< "$once")" = "$once" ]
}
