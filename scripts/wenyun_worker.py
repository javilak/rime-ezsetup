"""Windows background HTTP worker for Rime's automatic Sogou candidates."""
import concurrent.futures
import ctypes
from ctypes import wintypes
import json
import logging
from pathlib import Path
import time
import urllib.error
import urllib.request

PIPE_NAME = r"\\.\pipe\RimeIceSogou"
ROOT = Path(__file__).resolve().parent
LOG_PATH = Path.home() / "AppData" / "Local" / "RimeIceSetup" / "wenyun-worker.log"
LOG_PATH.parent.mkdir(parents=True, exist_ok=True)
logging.basicConfig(filename=LOG_PATH, level=logging.WARNING,
                    format="%(asctime)s %(levelname)s %(message)s")
kernel = ctypes.WinDLL("kernel32", use_last_error=True)
kernel.CreateNamedPipeW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD,
                                   wintypes.DWORD, wintypes.DWORD, wintypes.DWORD,
                                   wintypes.DWORD, ctypes.c_void_p]
kernel.CreateNamedPipeW.restype = wintypes.HANDLE
kernel.ConnectNamedPipe.argtypes = [wintypes.HANDLE, ctypes.c_void_p]
kernel.DisconnectNamedPipe.argtypes = [wintypes.HANDLE]
kernel.CloseHandle.argtypes = [wintypes.HANDLE]
kernel.ReadFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD,
                           ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p]
kernel.WriteFile.argtypes = kernel.ReadFile.argtypes
kernel.FlushFileBuffers.argtypes = [wintypes.HANDLE]
executor = concurrent.futures.ThreadPoolExecutor(max_workers=2)
pending = []


def sogou_payload(pinyin):
    token = b"\x00\x05\x00\x00\x00\x00\x01"
    encoded = pinyin.encode("ascii")
    data = bytes((len(token) + len(encoded) + 3,)) + token + bytes((len(encoded),)) + encoded
    checksum = 0
    for value in data:
        checksum ^= value
    return data + bytes((checksum,))


def parse_sogou(response, pinyin, count):
    if len(response) < 22:
        return []
    item_count = int.from_bytes(response[18:20], "little")
    if item_count < 1 or item_count > 32:
        return []
    position = 20
    words = []
    try:
        for _ in range(item_count):
            word_size = int.from_bytes(response[position:position + 2], "little")
            position += 2
            word = response[position:position + word_size].decode("utf-16le")
            position += word_size
            if position + 2 > len(response):
                return []
            position += int.from_bytes(response[position:position + 2], "little") + 2
            if position + 2 > len(response):
                return []
            position += int.from_bytes(response[position:position + 2], "little") + 3
            if word:
                words.append({"text": word, "pinyin": pinyin})
            if len(words) >= count:
                break
    except (IndexError, UnicodeDecodeError, ValueError):
        return []
    return words


def fetch_sogou(pinyin, count, timeout):
    url = "https://shouji.sogou.com/web_ime/mobile.php?durtot=0&h=000000000000000&r=store_mf_wandoujia&v=3.7"
    request = urllib.request.Request(url, data=sogou_payload(pinyin),
        headers={"User-Agent": "Mozilla/5.0", "Content-Type": "application/octet-stream"})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return parse_sogou(response.read(65536), pinyin, count)


cache = {}
last_request = 0.0


def query(payload):
    global last_request
    request = json.loads(payload)
    pinyin = request.get("pinyin", "")
    if not (4 <= len(pinyin) <= 64 and pinyin.isascii() and pinyin.isalpha()):
        return {"words": []}
    now = time.monotonic()
    if pinyin in cache:
        expires, words = cache[pinyin]
        if expires > now:
            return {"words": words}
    pending[:] = [future for future in pending if not future.done()]
    if len(pending) >= 2:
        return {"words": []}
    time.sleep(max(0, 0.06 - (now - last_request)))
    last_request = time.monotonic()
    timeout = min(max(float(request.get("timeout", 0.18)), 0.05), 0.25)
    future = executor.submit(fetch_sogou, pinyin, 5, timeout)
    pending.append(future)
    try:
        words = future.result(timeout=timeout)
    except (TimeoutError, urllib.error.URLError, OSError):
        future.cancel()
        return {"words": []}
    if len(cache) >= 128:
        cache.pop(next(iter(cache)))
    cache[pinyin] = (now + 60, words)
    return {"words": words}


def serve():
    # The first-instance flag prevents duplicate workers sharing this pipe.
    pipe = kernel.CreateNamedPipeW(PIPE_NAME, 3 | 0x00080000, 0, 1, 65536, 8192, 1000, None)
    if pipe == ctypes.c_void_p(-1).value:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        while True:
            connected = kernel.ConnectNamedPipe(pipe, None)
            if not connected and ctypes.get_last_error() != 535:
                raise ctypes.WinError(ctypes.get_last_error())
            try:
                data = bytearray()
                count = wintypes.DWORD()
                buffer = ctypes.create_string_buffer(8192)
                while b"\n" not in data and len(data) < 8192:
                    if not kernel.ReadFile(pipe, buffer, len(buffer), ctypes.byref(count), None):
                        raise ctypes.WinError(ctypes.get_last_error())
                    if not count.value:
                        raise EOFError("Cloud request closed")
                    data.extend(buffer.raw[:count.value])
                response = query(data.split(b"\n", 1)[0])
            except Exception as error:
                response = {"error": type(error).__name__}
            try:
                body = (json.dumps(response, ensure_ascii=False) + "\n").encode("utf-8")
                count = wintypes.DWORD()
                kernel.WriteFile(pipe, body, len(body), ctypes.byref(count), None)
                kernel.FlushFileBuffers(pipe)
            finally:
                kernel.DisconnectNamedPipe(pipe)
    finally:
        kernel.CloseHandle(pipe)


if __name__ == "__main__":
    try:
        serve()
    except OSError as error:
        if error.winerror != 5:
            logging.exception("Cloud worker stopped")
        raise SystemExit(1)
