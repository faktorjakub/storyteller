"""Run a program where the user cannot see it and it cannot disturb the user.

    python tools/run_hidden.py [--timeout SECONDS] [--probe] <exe> [args...]

Example, running the smoke test with real rendering:

    python tools/run_hidden.py <godot.exe> --path . --disable-vsync --fixed-fps 60 --script tools/smoke_test.gd

Windows only. The program is started on a desktop inside its own window
station. It still gets a real window and the real GPU, so a game renders
normally and can save screenshots, but:

- its window is never shown and has no taskbar button,
- it cannot take keyboard focus from the window being worked in,
- capturing, confining or hiding the mouse cursor only affects that station,
- the user's mouse and keyboard never reach it, so they cannot steer a test.

A hidden desktop in the normal window station is not enough: mouse capture
from there still confines the real cursor.

Nothing presents frames to a screen there, so V-Sync makes a game crawl. Pass
Godot --disable-vsync, and --fixed-fps 60 to run at a fixed step as fast as
the machine allows.

Output (stdout and stderr) is forwarded and the exit code is passed through.
With --probe, the runner also watches the user's desktop while the program
runs and reports any change of foreground window or cursor confinement.
"""
import ctypes
import ctypes.wintypes as wt
import msvcrt
import os
import subprocess
import sys
import tempfile

DESKTOP_NAME = "HiddenRunner"
GENERIC_ALL = 0x10000000
STARTF_USESTDHANDLES = 0x100
UOI_NAME = 2
WAIT_TIMEOUT = 0x102
POLL_MS = 5

user32 = ctypes.WinDLL("user32", use_last_error=True)
kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)


class STARTUPINFOW(ctypes.Structure):
    _fields_ = [
        ("cb", wt.DWORD), ("lpReserved", wt.LPWSTR), ("lpDesktop", wt.LPWSTR), ("lpTitle", wt.LPWSTR),
        ("dwX", wt.DWORD), ("dwY", wt.DWORD), ("dwXSize", wt.DWORD), ("dwYSize", wt.DWORD),
        ("dwXCountChars", wt.DWORD), ("dwYCountChars", wt.DWORD), ("dwFillAttribute", wt.DWORD),
        ("dwFlags", wt.DWORD), ("wShowWindow", wt.WORD), ("cbReserved2", wt.WORD),
        ("lpReserved2", ctypes.c_void_p),
        ("hStdInput", wt.HANDLE), ("hStdOutput", wt.HANDLE), ("hStdError", wt.HANDLE),
    ]


class PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [("hProcess", wt.HANDLE), ("hThread", wt.HANDLE), ("dwProcessId", wt.DWORD), ("dwThreadId", wt.DWORD)]


user32.CreateWindowStationW.restype = wt.HANDLE
user32.CreateWindowStationW.argtypes = [wt.LPCWSTR, wt.DWORD, wt.DWORD, ctypes.c_void_p]
user32.GetProcessWindowStation.restype = wt.HANDLE
user32.SetProcessWindowStation.argtypes = [wt.HANDLE]
user32.CloseWindowStation.argtypes = [wt.HANDLE]
user32.GetUserObjectInformationW.argtypes = [wt.HANDLE, ctypes.c_int, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD)]
user32.CreateDesktopW.restype = wt.HANDLE
user32.CreateDesktopW.argtypes = [wt.LPCWSTR, wt.LPCWSTR, ctypes.c_void_p, wt.DWORD, wt.DWORD, ctypes.c_void_p]
user32.CloseDesktop.argtypes = [wt.HANDLE]
user32.GetForegroundWindow.restype = wt.HWND
user32.GetClipCursor.argtypes = [ctypes.POINTER(wt.RECT)]
kernel32.CreateProcessW.argtypes = [
    wt.LPCWSTR, wt.LPWSTR, ctypes.c_void_p, ctypes.c_void_p, wt.BOOL, wt.DWORD,
    ctypes.c_void_p, wt.LPCWSTR, ctypes.POINTER(STARTUPINFOW), ctypes.POINTER(PROCESS_INFORMATION),
]
kernel32.WaitForSingleObject.argtypes = [wt.HANDLE, wt.DWORD]
kernel32.GetExitCodeProcess.argtypes = [wt.HANDLE, ctypes.POINTER(wt.DWORD)]
kernel32.TerminateProcess.argtypes = [wt.HANDLE, wt.UINT]
kernel32.CloseHandle.argtypes = [wt.HANDLE]


def _last_error():
    return ctypes.WinError(ctypes.get_last_error())


def _create_hidden_desktop():
    """Returns (station handle, desktop handle, "station\\desktop" name)."""
    # Only administrators may name a window station; unnamed ones get a
    # per-logon-session name from the system.
    station = user32.CreateWindowStationW(None, 0, GENERIC_ALL, None)
    if not station:
        raise _last_error()
    name = ctypes.create_unicode_buffer(256)
    needed = wt.DWORD()
    user32.GetUserObjectInformationW(station, UOI_NAME, name, ctypes.sizeof(name), ctypes.byref(needed))

    # A desktop is created in the calling process's window station, so step
    # into the new one just for this call.
    original = user32.GetProcessWindowStation()
    user32.SetProcessWindowStation(station)
    desktop = user32.CreateDesktopW(DESKTOP_NAME, None, None, 0, GENERIC_ALL, None)
    error = _last_error()
    user32.SetProcessWindowStation(original)
    if not desktop:
        user32.CloseWindowStation(station)
        raise error
    return station, desktop, name.value + "\\" + DESKTOP_NAME


def _user_desktop_state():
    clip = wt.RECT()
    user32.GetClipCursor(ctypes.byref(clip))
    return user32.GetForegroundWindow(), (clip.left, clip.top, clip.right, clip.bottom)


def main(argv):
    timeout = 300.0
    probe = False
    while argv and argv[0] in ("--timeout", "--probe"):
        flag = argv.pop(0)
        if flag == "--timeout":
            timeout = float(argv.pop(0))
        else:
            probe = True
    if not argv:
        sys.exit(__doc__)

    station, desktop, desktop_path = _create_hidden_desktop()

    # The child writes to a temporary file that is forwarded as it grows.
    log = tempfile.TemporaryFile()
    log_handle = msvcrt.get_osfhandle(log.fileno())
    os.set_handle_inheritable(log_handle, True)

    startup = STARTUPINFOW()
    startup.cb = ctypes.sizeof(startup)
    startup.lpDesktop = desktop_path
    startup.dwFlags = STARTF_USESTDHANDLES
    startup.hStdOutput = log_handle
    startup.hStdError = log_handle
    process = PROCESS_INFORMATION()
    command = ctypes.create_unicode_buffer(subprocess.list2cmdline(argv))

    before = _user_desktop_state()
    started = kernel32.CreateProcessW(None, command, None, None, True, 0, None, None,
                                      ctypes.byref(startup), ctypes.byref(process))
    if not started:
        error = _last_error()
        user32.CloseDesktop(desktop)
        user32.CloseWindowStation(station)
        raise error

    out = sys.stdout.buffer
    read_at = 0
    waited_ms = 0
    timed_out = False
    last = before
    focus_changes = 0
    clip_changes = 0
    while True:
        finished = kernel32.WaitForSingleObject(process.hProcess, POLL_MS) != WAIT_TIMEOUT
        log.seek(read_at)
        chunk = log.read()
        if chunk:
            read_at += len(chunk)
            out.write(chunk)
            out.flush()
        if probe:
            now = _user_desktop_state()
            focus_changes += now[0] != last[0]
            clip_changes += now[1] != last[1]
            last = now
        if finished:
            break
        waited_ms += POLL_MS
        if waited_ms >= timeout * 1000 and not timed_out:
            timed_out = True
            kernel32.TerminateProcess(process.hProcess, 124)

    code = wt.DWORD()
    kernel32.GetExitCodeProcess(process.hProcess, ctypes.byref(code))
    kernel32.CloseHandle(process.hThread)
    kernel32.CloseHandle(process.hProcess)
    user32.CloseDesktop(desktop)
    user32.CloseWindowStation(station)

    if timed_out:
        print("run_hidden: stopped after the %.0f s timeout" % timeout, file=sys.stderr)
    if probe:
        # Focus changes can also be the user switching windows themselves.
        print("run_hidden probe: on the user's desktop the foreground window changed %d time(s) "
              "and the cursor confinement changed %d time(s)" % (focus_changes, clip_changes), file=sys.stderr)
    return code.value


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
