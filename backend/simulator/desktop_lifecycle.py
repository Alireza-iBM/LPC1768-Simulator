"""Lifetime of a server started by the desktop application."""

import json
import os
import socket
import sys
import threading


def serve_desktop(app, stopping):
    from werkzeug.serving import ThreadedWSGIServer

    class DesktopServer(ThreadedWSGIServer):
        if sys.platform == 'win32':
            allow_reuse_address = False

        def server_bind(self):
            if sys.platform == 'win32':
                self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
            super().server_bind()

    instance = os.environ['LPC_DESKTOP_INSTANCE']

    @app.after_request
    def identify(response):
        response.headers['X-LPC-Desktop-Instance'] = instance
        return response

    port = int(os.environ.get('LPC_LAB_PORT', '8765'))
    try:
        server = DesktopServer('127.0.0.1', port, app)
    except SystemExit:
        # Werkzeug exits on bind failure. Let the OS choose an available port.
        server = DesktopServer('127.0.0.1', 0, app)
    with server:
        server.timeout = 0.1
        print('LPC_DESKTOP_READY ' + json.dumps([server.server_port, sys.executable]),
              flush=True)
        while not stopping.is_set():
            server.handle_request()


def watch_owner():
    if sys.platform == 'win32':
        _contain_windows_children()

    stopping = threading.Event()

    def watch():
        try:
            # Only the desktop isolate holds the write end of this pipe.
            # A raw read also lets Python finalize if startup raises while
            # the owner still holds the pipe open.
            os.read(sys.stdin.fileno(), 1)
        finally:
            stopping.set()
            # Bound a stuck import, request, or runtime teardown even when the
            # desktop process has already disappeared.
            threading.Event().wait(3)
            os._exit(1)

    threading.Thread(target=watch, name='lpc-desktop-owner', daemon=True).start()
    return stopping


def _contain_windows_children():
    import ctypes as c
    from ctypes import wintypes as w

    class BasicLimits(c.Structure):
        _fields_ = [
            ('process_time', c.c_int64), ('job_time', c.c_int64),
            ('flags', w.DWORD), ('min_working_set', c.c_size_t),
            ('max_working_set', c.c_size_t), ('active_processes', w.DWORD),
            ('affinity', c.c_size_t), ('priority', w.DWORD),
            ('scheduling_class', w.DWORD),
        ]

    class ExtendedLimits(c.Structure):
        _fields_ = [
            ('basic', BasicLimits), ('io_counters', c.c_uint64 * 6),
            ('process_memory', c.c_size_t), ('job_memory', c.c_size_t),
            ('peak_process_memory', c.c_size_t), ('peak_job_memory', c.c_size_t),
        ]

    kernel = c.WinDLL('kernel32', use_last_error=True)
    kernel.CreateJobObjectW.argtypes = [c.c_void_p, w.LPCWSTR]
    kernel.CreateJobObjectW.restype = w.HANDLE
    kernel.SetInformationJobObject.argtypes = [w.HANDLE, c.c_int, c.c_void_p, w.DWORD]
    kernel.AssignProcessToJobObject.argtypes = [w.HANDLE, w.HANDLE]
    kernel.GetCurrentProcess.restype = w.HANDLE
    kernel.CloseHandle.argtypes = [w.HANDLE]

    # Keep the unnamed, non-inheritable handle open until this Python process
    # exits. Windows then terminates any remaining compiler descendants.
    job = kernel.CreateJobObjectW(None, None)
    if not job:
        raise c.WinError(c.get_last_error())
    limits = ExtendedLimits()
    limits.basic.flags = 0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
    if not kernel.SetInformationJobObject(job, 9, c.byref(limits), c.sizeof(limits)):
        error = c.WinError(c.get_last_error())
        kernel.CloseHandle(job)
        raise error
    if not kernel.AssignProcessToJobObject(job, kernel.GetCurrentProcess()):
        error = c.WinError(c.get_last_error())
        kernel.CloseHandle(job)
        raise error
