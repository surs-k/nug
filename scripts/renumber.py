#!/usr/bin/env python3
# Ai - renumber.py FOLDER uid gid sub  uid gid sub
#      gives every file under FOLDER the new account's numbers: the account's
#      own uid and gid, and the 65536 numbers its containers use, which start
#      at sub; anything else keeps the owner it has
#      it stays on one file system and never follows a link
import os
import sys

RANGE = 65536


def new_id(old, own_was, sub_was, own_now, sub_now):
    if old == own_was:
        return own_now
    if sub_was <= old < sub_was + RANGE:
        return sub_now + old - sub_was
    return old


def main():
    top = sys.argv[1]
    u0, g0, s0, u1, g1, s1 = map(int, sys.argv[2:8])
    dev = os.lstat(top).st_dev

    def one(path):
        st = os.lstat(path)
        uid, gid = new_id(st.st_uid, u0, s0, u1, s1), new_id(st.st_gid, g0, s0, g1, s1)
        if (uid, gid) != (st.st_uid, st.st_gid):
            os.lchown(path, uid, gid)
            # a changed owner clears the set-id bits, so they go back on
            if not os.path.islink(path) and st.st_mode & 0o6000:
                os.chmod(path, st.st_mode & 0o7777)

    one(top)
    for folder, dirs, files in os.walk(top):
        for name in list(dirs):
            path = os.path.join(folder, name)
            one(path)
            if os.lstat(path).st_dev != dev:
                dirs.remove(name)
        for name in files:
            one(os.path.join(folder, name))


if __name__ == "__main__":
    main()
