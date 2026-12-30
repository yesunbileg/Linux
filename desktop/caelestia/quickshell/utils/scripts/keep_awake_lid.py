#!/usr/bin/python
"""Keep the internal display logically on while an existing sleep timer waits."""
import os
from pathlib import Path
import signal
import subprocess
import sys

UNIT = "yesko-keep-awake-sleep.timer"
LIGHTS = {"nvidia_wmi_ec_backlight": "backlight", "dell::kbd_backlight": "leds"}


class Guard:
    """All power decisions stay with the existing timer; own only this lid lease."""

    def __init__(self, hardware, lights, warn):
        self.hw, self.lights, self.warn = hardware, lights, warn
        self.lease = None
        self.saved = {}

    def _restore(self):
        failures = []
        for name, original in list(self.saved.items()):
            try:
                if self.hw.read(name) != original:
                    self.hw.write(name, original)
                del self.saved[name]
            except Exception as exc:
                failures.append(f"{name}: {exc}")
        if failures:
            raise OSError("restore failed: " + "; ".join(failures))

    def stop(self):
        try:
            self._restore()
        finally:
            if self.lease is not None:
                self.hw.release(self.lease)
                self.lease = None

    def sync(self, waiting, closed):
        if not waiting:
            self.stop()
            return False
        try:
            if self.lease is None:
                self.lease = self.hw.acquire()
            if closed and not self.saved:
                # Capture all levels before changing either. Do not overwrite
                # backups on repeated lid or systemd notifications.
                self.saved = {name: self.hw.read(name) for name in self.lights}
                for name, old in self.saved.items():
                    if old:
                        self.hw.write(name, 0)
            elif not closed:
                self._restore()
            return True
        except Exception:
            try:
                self.stop()
            except Exception as cleanup:
                self.warn(str(cleanup))
            raise


class Hardware:
    def __init__(self, login):
        self.login = login

    def acquire(self):
        # A low-level lid switch lease is NOT a sleep inhibitor. The timer's
        # explicit suspend, manual suspend and thermal protections still apply.
        return self.login.Inhibit("handle-lid-switch", "Caelestia Keep Awake",
                                  "Active sleep timer owns lid handling", "block",
                                  timeout=3).take()

    @staticmethod
    def release(fd):
        os.close(fd)

    @staticmethod
    def read(name):
        return int((Path("/sys/class") / LIGHTS[name] / name / "brightness").read_text())

    def write(self, name, value):
        subprocess.run(["/usr/bin/brightnessctl", "-n0", "-q", "-d", name, "s", str(value)],
                       check=True, timeout=3, stdin=subprocess.DEVNULL)
        if self.read(name) != value:
            raise OSError(f"{name} did not accept {value}")


def run():
    import dbus
    from dbus.mainloop.glib import DBusGMainLoop
    from gi.repository import GLib, GLibUnix

    DBusGMainLoop(set_as_default=True)
    session, system = dbus.SessionBus(), dbus.SystemBus()
    sd, li = "org.freedesktop.systemd1", "org.freedesktop.login1"
    props = "org.freedesktop.DBus.Properties"
    mgr_path, login_path = "/org/freedesktop/systemd1", "/org/freedesktop/login1"
    manager = dbus.Interface(session.get_object(sd, mgr_path), sd + ".Manager")
    login = system.get_object(li, login_path)
    login_props = dbus.Interface(login, props)
    # Subscribe before checking state so a cancellation cannot be missed.
    manager.Subscribe(timeout=3)
    try:
        path = str(manager.GetUnit(UNIT, timeout=3))
    except dbus.DBusException as exc:
        if exc.get_dbus_name() == sd + ".NoSuchUnit":
            return 0
        raise
    unit = dbus.Interface(session.get_object(sd, path), props)

    def waiting():
        try:
            info = unit.GetAll(sd + ".Unit", timeout=3)
            return (info.get("ActiveState"), info.get("SubState")) == ("active", "waiting")
        except dbus.DBusException as exc:
            if exc.get_dbus_name() in (sd + ".NoSuchUnit", "org.freedesktop.DBus.Error.UnknownObject"):
                return False
            raise

    if not waiting():
        return 0
    loop = GLib.MainLoop()
    warn = lambda msg: print("Caelestia lid guard:", msg, file=sys.stderr, flush=True)
    guard = Guard(Hardware(dbus.Interface(login, li + ".Manager")), tuple(LIGHTS), warn)
    status = 0

    def refresh(*_):
        nonlocal status
        try:
            active = waiting()
            closed = bool(login_props.Get(li + ".Manager", "LidClosed", timeout=3)) if active else False
            if guard.sync(active, closed):
                return True
        except Exception as exc:
            warn(str(exc))
            status = 1
        loop.quit()
        return False

    def stop(*_):
        loop.quit()
        return False

    session.add_signal_receiver(refresh, signal_name="PropertiesChanged", dbus_interface=props,
                                bus_name=sd, path=path)
    def removed(name, _path):
        if name == UNIT:
            refresh()
    session.add_signal_receiver(removed, signal_name="UnitRemoved", dbus_interface=sd + ".Manager",
                                bus_name=sd, path=mgr_path)

    def lid_change(interface, changed, invalidated):
        if interface == li + ".Manager" and ("LidClosed" in changed or "LidClosed" in invalidated):
            refresh()
    system.add_signal_receiver(lid_change, signal_name="PropertiesChanged", dbus_interface=props,
                               bus_name=li, path=login_path)
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, sig, stop)

    try:
        if refresh():
            # D-Bus events drive normal changes. A slow bounded check also
            # handles missed notifications or a vanished systemd user bus.
            GLib.timeout_add_seconds(15, refresh)
            loop.run()
    finally:
        guard.stop()
    return status



if __name__ == "__main__":
    try:
        sys.exit(run())
    except Exception as exc:
        print("Caelestia lid guard:", exc, file=sys.stderr)
        sys.exit(1)
