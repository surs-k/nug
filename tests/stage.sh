#!/usr/bin/env bash

	# Ai - a tiny stage for the tests in lib.bats
	#      it loads the library the way every stage does, then runs the lines
	#      it is given, so each helper is tested inside a real stage
	#      the tests give it a throwaway HOME and LOGDIR, so nothing real is
	#      read or written
	#
	#      stage.sh 'lines of bash'

# shellcheck source=../scripts/00-lib.sh
source "$(dirname "$0")/../scripts/00-lib.sh"

	# Ai - a failed try waits 30 seconds, then 2 minutes, the tests skip that
LIMIT_WAITS=(0 0)

eval "$1"
