package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"os"

	"golang.org/x/sys/windows"
)

// Tests override the name at link time, never the user's running pipe.
var pipeName = "RimeIceSogou"

func exchange(pipe windows.Handle, service *service, health []byte) {
	var buf [8192]byte
	used := 0
	for used < len(buf) {
		var n uint32
		if err := windows.ReadFile(pipe, buf[used:], &n, nil); err != nil || n == 0 {
			return
		}
		used += int(n)
		if bytes.IndexByte(buf[:used], 10) >= 0 {
			break
		}
	}
	var q request
	reply := []byte("{\"words\":[]}")
	if json.Unmarshal(buf[:used], &q) == nil {
		if q.Health {
			reply = health
		} else if words := service.query(q); len(words) > 0 {
			reply, _ = json.Marshal(map[string][]word{"words": words})
		} else if _, busy := service.pending[q.Pinyin]; busy && (q.Mode == "start" || q.Mode == "poll") {
			reply = []byte("{\"words\":[],\"pending\":true}")
		}
	}
	var written uint32
	if windows.WriteFile(pipe, append(reply, 10), &written, nil) == nil {
		windows.FlushFileBuffers(pipe)
	}
}

func main() {
	path, err := os.Executable()
	if err != nil {
		os.Exit(1)
	}
	data, err := os.ReadFile(path)
	if err != nil {
		os.Exit(1)
	}
	health, _ := json.Marshal(map[string]any{"pid": os.Getpid(), "sha256": fmt.Sprintf("%x", sha256.Sum256(data))})
	name, err := windows.UTF16PtrFromString("\\\\.\\pipe\\" + pipeName)
	if err != nil {
		os.Exit(1)
	}
	pipe, err := windows.CreateNamedPipe(name, windows.PIPE_ACCESS_DUPLEX|windows.FILE_FLAG_FIRST_PIPE_INSTANCE, windows.PIPE_REJECT_REMOTE_CLIENTS, 1, 65536, 8192, 1000, nil)
	if err != nil {
		os.Exit(1)
	}
	defer windows.CloseHandle(pipe)
	service := newService()
	for {
		err := windows.ConnectNamedPipe(pipe, nil)
		if err != nil && err != windows.ERROR_PIPE_CONNECTED {
			os.Exit(1)
		}
		exchange(pipe, service, health)
		windows.DisconnectNamedPipe(pipe)
	}
}
