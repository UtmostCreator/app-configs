# TODO(niri-trial): GTK chooser coverage for T-0032.
import sys
from pathlib import Path

from gi.repository import Gio, GLib

method = sys.argv[1]
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
desktop = "org.freedesktop.portal.Desktop"
loop = GLib.MainLoop()
result = []


def response(_bus, _sender, path, _interface, _name, parameters):
    if path == request:
        result.append(parameters.unpack())
        loop.quit()


bus.signal_subscribe(desktop, "org.freedesktop.portal.Request", "Response", None, None,
                     Gio.DBusSignalFlags.NONE, response)
request, = bus.call_sync(
    desktop, "/org/freedesktop/portal/desktop", "org.freedesktop.portal.FileChooser",
    method, GLib.Variant("(ssa{sv})", ("", method, {})), None, Gio.DBusCallFlags.NONE, 10000,
).unpack()
loop.run()
status, data = result[0]
assert status == 0, status
assert data["uris"] == [f"file:///tmp/{method}"], data
path = Path("/tmp") / method
if method == "OpenFile":
    assert path.read_text() == "fixture"
else:
    path.write_text("saved")
Path(f"/tmp/{method}.complete").touch()
