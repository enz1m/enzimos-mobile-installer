#!/usr/bin/env python3
"""Minimal MPRIS player on the session bus for testing the shell's Now Playing widget."""
from gi.repository import Gio, GLib

XML = """
<node>
 <interface name="org.mpris.MediaPlayer2">
  <property name="Identity" type="s" access="read"/>
 </interface>
 <interface name="org.mpris.MediaPlayer2.Player">
  <method name="PlayPause"/><method name="Next"/><method name="Previous"/>
  <property name="PlaybackStatus" type="s" access="read"/>
  <property name="Metadata" type="a{sv}" access="read"/>
 </interface>
</node>"""
tracks = [("Midnight City", ["M83"]), ("Teardrop", ["Massive Attack"]), ("Intro", ["The xx"])]
state = {"i": 0, "playing": True}

def get_prop(conn, sender, path, iface, prop):
    if prop == "Identity":
        return GLib.Variant("s", "Demo Player")
    if prop == "PlaybackStatus":
        return GLib.Variant("s", "Playing" if state["playing"] else "Paused")
    if prop == "Metadata":
        t, a = tracks[state["i"]]
        return GLib.Variant("a{sv}", {"xesam:title": GLib.Variant("s", t),
                                      "xesam:artist": GLib.Variant("as", a),
                                      "xesam:album": GLib.Variant("s", "Demo")})

def call(conn, sender, path, iface, method, params, inv):
    if method == "PlayPause":
        state["playing"] = not state["playing"]
    elif method == "Next":
        state["i"] = (state["i"] + 1) % len(tracks)
    elif method == "Previous":
        state["i"] = (state["i"] - 1) % len(tracks)
    inv.return_value(None)

node = Gio.DBusNodeInfo.new_for_xml(XML)
def on_bus(conn, name):
    for iface in node.interfaces:
        conn.register_object("/org/mpris/MediaPlayer2", iface, call, get_prop, None)
Gio.bus_own_name(Gio.BusType.SESSION, "org.mpris.MediaPlayer2.demo", 0, on_bus, None, None)
GLib.MainLoop().run()
