#!/usr/bin/env python3
# Ai - places.py FILE "url|name|icon"...
#      adds folders to the places at the side of KDE's file manager, whose list
#      is an XBEL file; a folder that is in it already is left as it is
import os
import sys
import xml.etree.ElementTree as ET

BOOKMARK = "http://www.freedesktop.org/standards/desktop-bookmarks"
KDE = "http://www.kde.org"


def main():
    path, wanted = sys.argv[1], [a.split("|") for a in sys.argv[2:]]
    ET.register_namespace("bookmark", BOOKMARK)
    if os.path.exists(path):
        root = ET.parse(path).getroot()
    else:
        root = ET.Element("xbel", version="1.0")
    have = {b.get("href", "").rstrip("/") for b in root.iter("bookmark")}
    added = 0
    for url, name, icon in wanted:
        if url in have:
            continue
        b = ET.SubElement(root, "bookmark", href=url)
        ET.SubElement(b, "title").text = name
        info = ET.SubElement(b, "info")
        meta = ET.SubElement(info, "metadata", owner="http://freedesktop.org")
        ET.SubElement(meta, "{%s}icon" % BOOKMARK, name=icon)
        meta = ET.SubElement(info, "metadata", owner=KDE)
        ET.SubElement(meta, "ID").text = "rebuild/%d" % len(have | {url})
        have.add(url)
        added += 1
    if added:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        ET.ElementTree(root).write(path + ".new", encoding="UTF-8", xml_declaration=True)
        os.replace(path + ".new", path)


if __name__ == "__main__":
    main()
