# Dream: one line of help at the top of a new terminal, now and then.
# kitty calls this when a window gets its size, before the shell in it has said
# anything. The line stands ready in a file, written by shell/core/Hints.qml,
# so no program is started and any shell will do. Whatever goes wrong here,
# the terminal just opens without a hint.

import os
import time

FILE = os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.expanduser('~/.local/state'), 'dream', 'hint')


def on_resize(boss, window, data):
	if getattr(window, 'dream_was_here', False):
		return
	window.dream_was_here = True
	try:
		child = window.child
		# only a shell by itself: not a program, not a second one in the same tab
		if not child.is_default_shell or len(child.argv) > 1 or len(window.tabref() or ()) > 1:
			return
		with open(FILE, encoding='utf-8') as f:
			when, _, wide = f.readline().partition(' ')
			line = f.readline().rstrip('\n')
		now = int(time.time())
		if not when.isdigit() or int(when) > now or not line or int(wide) >= window.screen.columns:
			return
		# written to the terminal itself, as a program in it would
		tty = os.open(os.ptsname(child.child_fd), os.O_WRONLY | os.O_NOCTTY | os.O_NONBLOCK)
		try:
			os.write(tty, (line + '\r\n').encode())
		finally:
			os.close(tty)
		with open(FILE, 'w', encoding='utf-8') as f:
			f.write(f'used {now}\n')
	except Exception:
		pass
