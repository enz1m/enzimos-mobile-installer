#!/usr/bin/env python3
"""An app's AppStream metainfo under its phone id and name (tools/flatpak/build_apps.sh).

  phone_metainfo.py <metainfo.xml> <id> <name> <summary>  → stdout

The desktop app's metainfo may use another id (dev.enzim.Photos, dev.enzim.Messages) and name
("Messages"); on the phone the app is the one its desktop entry names ("Chats"), so the id, the
desktop launchable and the untranslated name are replaced, and the summary when it has none.
"""
import sys
import xml.etree.ElementTree as ET

path, app_id, name, summary = sys.argv[1:]
tree = ET.parse(path)
root = tree.getroot()
LANG = "{http://www.w3.org/XML/1998/namespace}lang"


def child(tag):
    node = root.find(tag)
    if node is None:
        node = ET.SubElement(root, tag)
    return node


child("id").text = app_id
for launchable in root.findall("launchable"):
    root.remove(launchable)
ET.SubElement(root, "launchable", {"type": "desktop-id"}).text = f"{app_id}.desktop"
for node in root.findall("name"):
    if LANG in node.attrib:
        root.remove(node)
    else:
        node.text = name
if root.find("name") is None:
    ET.SubElement(root, "name").text = name
if root.find("summary") is None:
    ET.SubElement(root, "summary").text = summary
# (a provides list naming the desktop id would point at the other id)
for provides in root.findall("provides"):
    root.remove(provides)
ET.indent(tree)
sys.stdout.write(ET.tostring(root, encoding="unicode", xml_declaration=True) + "\n")
