//go:build linux || darwin

package main

import (
	"net"
	"os"
	"path/filepath"
	"time"
)

func connect() connection {
	dirs := []string{os.Getenv("XDG_RUNTIME_DIR"), os.Getenv("TMPDIR"),
		os.Getenv("TMP"), os.Getenv("TEMP"), "/tmp"}
	seen := make(map[string]bool)
	deadline := time.Now().Add(time.Second)
	for _, dir := range dirs {
		if !filepath.IsAbs(dir) || seen[dir] {
			continue
		}
		seen[dir] = true
		for i := 0; i < 10 && time.Now().Before(deadline); i++ {
			c, err := net.DialTimeout("unix", filepath.Join(dir, endpoint(i)), 100*time.Millisecond)
			if err == nil {
				return c
			}
		}
	}
	return nil
}
