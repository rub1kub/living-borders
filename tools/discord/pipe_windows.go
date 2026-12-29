package main

import (
	"os"
	"syscall"
)

func connect() connection {
	for i := 0; i < 10; i++ {
		name := "\\\\?\\pipe\\" + endpoint(i)
		path, err := syscall.UTF16PtrFromString(name)
		if err != nil {
			return nil
		}
		// Overlapped I/O lets us update activity while waiting for a ping.
		const flags = syscall.FILE_FLAG_OVERLAPPED | 0x00100000 // SECURITY_SQOS_PRESENT, anonymous
		h, err := syscall.CreateFile(path, syscall.GENERIC_READ|syscall.GENERIC_WRITE,
			0, nil, syscall.OPEN_EXISTING, flags, 0)
		if err == nil {
			return os.NewFile(uintptr(h), name)
		}
	}
	return nil
}
