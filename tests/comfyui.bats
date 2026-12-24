#!/usr/bin/env bats

	# Ai - ComfyUI's weekly update and its way back, tried in a throwaway
	#      folder with plain folders in place of ComfyUI: no account, no
	#      service and no download here, the VM test proves those

setup() {
	export COMFY_BASE="$BATS_TEST_TMPDIR/base" COMFY_SHARE="$BATS_TEST_TMPDIR/share"
	unset NOTIFY_SOCKET
	mkdir -p "$COMFY_BASE" "$COMFY_SHARE"
	source "$BATS_TEST_DIRNAME/../scripts/comfyui-run.sh"
}

	# Ai - a stand-in ComfyUI: a folder that knows its version
fake() {
	mkdir -p "$COMFY_BASE/$1"
	printf '__version__ = "%s"\n' "$2" > "$COMFY_BASE/$1/comfyui_version.py"
}

is() { [[ "$(version "$COMFY_BASE/$1")" == "$2" ]]; }

@test "comfyui: an update is due after a week, and a failed one waits a day" {
	touch "$COMFY_BASE/updated"
	run due
	[[ "$status" != 0 ]]
	touch -d '8 days ago' "$COMFY_BASE/updated"
	due
	touch "$COMFY_BASE/tried"
	run due
	[[ "$status" != 0 ]]
	touch -d '2 days ago' "$COMFY_BASE/tried"
	due
}

@test "comfyui: an update that will not start gives way to the version from before" {
	fake ComfyUI 2.0; fake aside 1.0; fake previous 0.9
	put_back
	is ComfyUI 1.0
	is previous 0.9
	[[ ! -e "$COMFY_BASE/aside" && ! -e "$COMFY_BASE/broken" ]]
}

@test "comfyui: an update that starts leaves the version from before as previous" {
	fake ComfyUI 2.0; fake aside 1.0; fake previous 0.9
	proven
	is ComfyUI 2.0
	is previous 1.0
	[[ ! -e "$COMFY_BASE/aside" && ! -e "$COMFY_BASE/old" && -e "$COMFY_BASE/updated" ]]
}

@test "comfyui: an ordinary start touches neither version nor the update's date" {
	fake ComfyUI 2.0; fake previous 1.0
	heal
	proven
	is ComfyUI 2.0
	is previous 1.0
	[[ ! -e "$COMFY_BASE/updated" ]]
}

@test "comfyui: power lost during an update, at any moment, ends on the version from before" {
		# while updating
	fake ComfyUI 2.0; fake aside 1.0
	heal; is ComfyUI 1.0
		# between the two moves of going back
	rm -rf "$COMFY_BASE"; fake aside 1.0; fake broken 2.0
	heal; is ComfyUI 1.0
	[[ ! -e "$COMFY_BASE/broken" ]]
		# while the copy was being made
	rm -rf "$COMFY_BASE"; fake ComfyUI 1.0; mkdir "$COMFY_BASE/aside.part"
	heal; is ComfyUI 1.0
	[[ ! -e "$COMFY_BASE/aside.part" && ! -e "$COMFY_BASE/aside" ]]
}

@test "comfyui: previous version swaps, twice is back, and the week starts anew" {
	fake ComfyUI 2.0; fake previous 1.0
	touch -d '8 days ago' "$COMFY_BASE/updated"
	previous
	is ComfyUI 1.0
	is previous 2.0
	run due
	[[ "$status" != 0 ]]
	previous
	is ComfyUI 2.0
}

@test "comfyui: previous version without one says so and changes nothing" {
	fake ComfyUI 1.0
	run previous
	[[ "$status" == 1 && "$output" == *"no earlier version"* ]]
	is ComfyUI 1.0
}

@test "comfyui: the copy set aside is ComfyUI, its Python and its nodes, not its leftovers" {
	fake ComfyUI 1.0
	mkdir -p "$APP/.venv/bin" "$APP/custom_nodes/pack" "$APP/temp"
	update_nodes() { return 0; }
	COMFY=false
	run update
	[[ "$status" != 0 ]]
	is aside 1.0
	[[ -d "$COMFY_BASE/aside/.venv/bin" && -d "$COMFY_BASE/aside/custom_nodes/pack" ]]
	[[ ! -e "$COMFY_BASE/aside/temp" && -e "$COMFY_BASE/tried" ]]
}

@test "comfyui: a registry pack that is behind is moved to the newest version, others are left" {
	mkdir -p "$APP"/custom_nodes/{behind,current,Clone}
	touch "$APP"/custom_nodes/{behind,current}/.tracking
	run registry_packs <<< '{"data": {"packs": [
		{"name": "behind", "latest": "1.2", "outdated": true},
		{"name": "current", "latest": "3.0", "outdated": false},
		{"name": "clone", "latest": "2.0", "outdated": true}]}}'
	[[ "$output" == "behind@1.2" ]]
		# no internet: outdated says nothing, or has no answer in it
	run registry_packs <<< '{"data": null}'
	[[ "$status" == 0 && -z "$output" ]]
}

@test "comfyui: a cloned pack is named by its folder and by its registry name" {
	mkdir -p "$APP"/custom_nodes/{My-Pack/.git,plain/.git,registry}
	printf '[project]\nname = "My-pack"\nversion = "1"\n[tool.comfy]\nname = "no"\n' > "$APP/custom_nodes/My-Pack/pyproject.toml"
	run git_packs
	[[ "$output" == $'My-Pack\nmy-pack\nplain' ]]
}

@test "comfyui: the version is read from ComfyUI's own file, empty without one" {
	fake ComfyUI 0.50.0
	[[ "$(version "$APP")" == 0.50.0 ]]
	[[ -z "$(version "$COMFY_BASE/nothing")" ]]
}
