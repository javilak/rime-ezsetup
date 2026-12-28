package main

import (
	"encoding/hex"
	"testing"
	"time"
)

func TestProtocol(t *testing.T) {
	if hex.EncodeToString(payload("nihao")) != "0f00050000000001056e6968616f6f" {
		t.Fatal("incompatible request")
	}
	data := append(make([]byte, 18), 1, 0, 4, 0, 0x60, 0x4f, 0x7d, 0x59, 0, 0, 0, 0, 0)
	if got := parse(data, "nihao"); len(got) != 1 || got[0].Text != "你好" {
		t.Fatal(got)
	}
	for i := range data {
		if len(parse(data[:i], "nihao")) != 0 {
			t.Fatal("truncated reply", i)
		}
	}
}

func TestBudget(t *testing.T) {
	for _, tc := range []struct{ length, interval, want int }{{15, 90, 28}, {16, 89, 28}, {16, 90, 55}} {
		if budget(tc.length, time.Duration(tc.interval)*time.Millisecond) != time.Duration(tc.want)*time.Millisecond {
			t.Fatal(tc)
		}
	}
}

func TestLateResultAndLimits(t *testing.T) {
	s := newService()
	s.lookup = func(string, time.Duration) []word { panic("unexpected request") }
	q := request{Pinyin: "nihao"}
	s.pending[q.Pinyin] = make(chan result, 1)
	s.pending["other"] = make(chan result, 1)
	if s.query(q) != nil || s.query(request{Pinyin: "third"}) != nil {
		t.Fatal("in-flight limit")
	}
	s.pending[q.Pinyin] <- result{[]word{{"你好", "nihao"}}, time.Now().Add(time.Minute)}
	for range 2 {
		if got := s.query(q); len(got) != 1 || got[0].Text != "你好" {
			t.Fatal(got)
		}
	}
	s.lastRequest = time.Now()
	if s.query(request{Pinyin: "third"}) != nil {
		t.Fatal("throttle")
	}
	for i := range 130 {
		s.collect(string(rune(i+65)), result{[]word{{"词", "ci"}}, time.Now().Add(time.Minute)})
	}
	if len(s.cache) != 128 {
		t.Fatal(len(s.cache))
	}
}
