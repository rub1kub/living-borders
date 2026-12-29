package main

import (
	"encoding/binary"
	"encoding/json"
	"io"
	"net"
	"strings"
	"testing"
	"testing/synctest"
)

// Only in-memory pipes. The production endpoint resolver is never invoked.
func TestLifecycle(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		requests := make(chan *activity)
		reports := make(chan byte, 8)
		servers := make(chan net.Conn, 1)
		dial := func() connection {
			client, server := net.Pipe()
			servers <- server
			return client
		}
		go run("111111111111111111", 321, requests, dial, func(s byte) { reports <- s })
		var server net.Conn
		receive := func(op uint32) string {
			t.Helper()
			var head [2]uint32
			if binary.Read(server, binary.LittleEndian, &head) != nil || head[0] != op || head[1] > 2048 {
				t.Fatalf("bad frame, expected opcode %d", op)
			}
			body := make([]byte, head[1])
			if _, err := io.ReadFull(server, body); err != nil {
				t.Fatal(err)
			}
			return string(body)
		}
		next := func() {
			t.Helper()
			server = <-servers
			if receive(0) != `{"client_id":"111111111111111111","v":1}` {
				t.Fatal("handshake")
			}
		}
		expect := func(want byte) {
			t.Helper()
			if got := <-reports; got != want {
				t.Fatalf("status %c, want %c", got, want)
			}
		}
		ready := func() {
			t.Helper()
			if !send(server, 1, []byte(`{"evt":"READY","data":{"user":{"username":"private"}}}`)) {
				t.Fatal("READY")
			}
			expect('+')
		}
		next()
		expect('-') // Handshake timeout. synctest advances the clock without sleeping.
		next()
		send(server, 3, []byte("ping"))
		if receive(4) != "ping" {
			t.Fatal("PONG")
		}
		ready()
		requests <- &activity{Details: "Игра"}
		initial := receive(1)
		if !strings.Contains(initial, `"pid":321`) || !strings.Contains(initial, "Игра") || strings.Contains(initial, "private") {
			t.Fatal("wrong process, missing details or leaked READY data")
		}
		if !strings.Contains(initial, `"large_image":"priliv"`) {
			t.Fatal("missing game crest")
		}
		send(server, 1, []byte(`{"cmd":"SET_ACTIVITY","nonce":"1"}`))
		expect('*')
		// A repeated acknowledgement cannot confirm the next update.
		send(server, 1, []byte(`{"cmd":"SET_ACTIVITY","nonce":"1"}`))
		send(server, 1, []byte(`{"evt":"ERROR"}`))
		expect('-')
		next()
		ready()
		if !strings.Contains(receive(1), "Игра") {
			t.Fatal("lost activity on reconnect")
		}
		expect('-') // Missing SET_ACTIVITY acknowledgement.
		next()
		ready()
		receive(1)
		server.Close()
		expect('-')
		next()
		ready()
		receive(1)
		close(requests)
		if !strings.Contains(receive(1), `"activity":null`) {
			t.Fatal("status not cleared")
		}
		if n, err := server.Read(make([]byte, 1)); n != 0 || err != io.EOF {
			t.Fatal("connection still open")
		}
	})
}

func TestInputSchema(t *testing.T) {
	updates := make(chan *activity, 2)
	readInput(strings.NewReader(`{"state":"PvP","party":{"size":[2,4],"id":"private"},"secrets":{"join":"private"},"invites":[],"user":"private","assets":{"large_image":"private"}}`+"\nnull\n"), updates)
	data, err := json.Marshal(<-updates)
	if err != nil || string(data) != `{"state":"PvP","party":{"size":[2,4]}}` {
		t.Fatal("unexpected fields")
	}
	if a, ok := <-updates; a != nil || !ok {
		t.Fatal("explicit clear")
	}
	if _, ok := <-updates; ok {
		t.Fatal("missing EOF")
	}
}
