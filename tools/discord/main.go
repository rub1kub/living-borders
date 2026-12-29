// tide-rpc speaks only local RPC. stdin is JSON lines of activity (null clears).
// stdout carries only connection and acknowledgement flags. READY data stays local.
package main

import (
	"bufio"
	"encoding/binary"
	"encoding/json"
	"io"
	"os"
	"strconv"
	"time"
)

// Windows integration checks link a unique fake prefix. There is no runtime override.
var prefix = "discord-ipc-"

func endpoint(i int) string { return prefix + strconv.Itoa(i) }

type connection interface {
	io.ReadWriteCloser
	SetWriteDeadline(time.Time) error
}

type activity struct {
	Details string `json:"details,omitempty"`
	State   string `json:"state,omitempty"`
	Party   *struct {
		Size [2]int `json:"size"`
	} `json:"party,omitempty"`
}

type frame struct {
	op   uint32
	body []byte
}

// IPC uses two little-endian uint32s followed by exactly length bytes.
func readFrames(c connection, done <-chan struct{}, frames chan<- frame) {
	defer close(frames)
	for {
		var head [2]uint32
		if binary.Read(c, binary.LittleEndian, &head) != nil || head[1] > 64*1024 {
			return
		}
		f := frame{head[0], make([]byte, head[1])}
		if _, err := io.ReadFull(c, f.body); err != nil {
			return
		}
		select {
		case frames <- f:
		case <-done:
			return
		}
	}
}

func send(c connection, op uint32, body []byte) bool {
	buf := binary.LittleEndian.AppendUint32(nil, op)
	buf = binary.LittleEndian.AppendUint32(buf, uint32(len(body)))
	buf = append(buf, body...)
	if c.SetWriteDeadline(time.Now().Add(500*time.Millisecond)) != nil {
		return false
	}
	n, err := c.Write(buf)
	return err == nil && n == len(buf)
}

func post(c connection, pid int, nonce string, a *activity) bool {
	// This is a Discord application asset key. Never accept image URLs,
	// room codes or invitation secrets on the input pipe.
	var payload any
	if a != nil {
		payload = struct {
			*activity
			Assets map[string]string `json:"assets"`
		}{a, map[string]string{"large_image": "priliv"}}
	}
	body, _ := json.Marshal(map[string]any{
		"cmd": "SET_ACTIVITY", "nonce": nonce,
		"args": map[string]any{"pid": pid, "activity": payload},
	})
	return send(c, 1, body)
}

func run(id string, pid int, updates <-chan *activity, dial func() connection, report func(byte)) {
	hello, _ := json.Marshal(map[string]any{"v": 1, "client_id": id})
	var c connection
	var frames chan frame
	var done chan struct{}
	var last *activity
	var nonce string
	var seq int
	ready := false
	wakeup := time.After(0)
	update := func() bool {
		seq++
		nonce = strconv.Itoa(seq)
		wakeup = time.After(8 * time.Second)
		return post(c, pid, nonce, last)
	}
	for {
		select {
		case a, ok := <-updates:
			if !ok { // EOF on either normal shutdown or loss of the game process.
				if ready {
					post(c, pid, "clear", nil)
				}
				if c != nil {
					close(done)
					c.Close()
				}
				return
			}
			last = a
			if !ready || update() {
				continue
			}
		case <-wakeup:
			// A live socket means its handshake or command timed out.
			if c == nil {
				c = dial()
				if c != nil {
					done = make(chan struct{})
					frames = make(chan frame)
					go readFrames(c, done, frames)
					if send(c, 0, hello) {
						wakeup = time.After(5 * time.Second)
						continue
					}
				}
			}
		case f, ok := <-frames:
			if !ok {
				break
			}
			switch f.op {
			case 3:
				if send(c, 4, f.body) {
					continue
				}
			case 4:
				continue
			case 1:
				var reply struct{ Evt, Cmd, Nonce string }
				if json.Unmarshal(f.body, &reply) != nil || reply.Evt == "ERROR" {
					break
				}
				if !ready && reply.Evt == "READY" {
					ready = true
					wakeup = nil
					report('+')
					if last != nil && !update() {
						break
					}
				} else if ready && reply.Cmd == "SET_ACTIVITY" && reply.Nonce == nonce && wakeup != nil {
					wakeup = nil
					if last != nil {
						report('*')
					} else {
						report('+')
					}
				}
				continue
			}
		}
		if c != nil {
			close(done)
			c.Close()
			c, frames = nil, nil
		}
		ready = false
		report('-')
		wakeup = time.After(30 * time.Second)
	}
}

func readInput(r io.Reader, updates chan<- *activity) {
	defer close(updates)
	scan := bufio.NewScanner(r)
	scan.Buffer(make([]byte, 1024), 2048)
	for scan.Scan() {
		var a *activity
		if json.Unmarshal(scan.Bytes(), &a) != nil {
			return
		}
		updates <- a
	}
}

func main() {
	if len(os.Args) != 3 {
		return
	}
	id := os.Args[1]
	if _, err := strconv.ParseUint(id, 10, 64); err != nil || len(id) < 17 || id[0] == '0' {
		return
	}
	pid, err := strconv.Atoi(os.Args[2])
	if err != nil || pid <= 0 {
		return
	}
	updates := make(chan *activity)
	go readInput(os.Stdin, updates)
	run(id, pid, updates, connect, func(status byte) { os.Stdout.Write([]byte{status}) })
}
