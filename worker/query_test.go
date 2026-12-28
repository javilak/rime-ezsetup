package main

import (
	"context"
	"encoding/hex"
	"testing"
	"testing/synctest"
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
	for _, tc := range []struct{ length, interval, want int }{{15, 90, 28}, {16, 89, 40}, {16, 90, 55}} {
		if budget(tc.length, time.Duration(tc.interval)*time.Millisecond) != time.Duration(tc.want)*time.Millisecond {
			t.Fatal(tc)
		}
	}
}

func TestLateResultAndLimits(t *testing.T) {
	s := newService()
	s.lookup = func(context.Context, string) []word { panic("unexpected request") }
	q := request{Pinyin: "nihao"}
	s.pending[q.Pinyin] = flight{make(chan result, 1), func() {}}
	s.pending["other"] = flight{make(chan result, 1), func() {}}
	if s.query(q) != nil || s.query(request{Pinyin: "third"}) != nil {
		t.Fatal("in-flight limit")
	}
	s.pending[q.Pinyin].done <- result{[]word{{"你好", "nihao"}}, time.Now().Add(time.Minute)}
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

func TestFastTyping(t *testing.T) {
	s := newService()
	s.lookup = func(_ context.Context, key string) []word { return []word{{"你好", key}, {"你号", key}} }
	s.query(request{Pinyin: "niha"})
	got := s.query(request{Pinyin: "nihao"})
	if len(got) != 2 || got[0].Pinyin != "nihao" || got[1].Text != "你号" {
		t.Fatalf("niha -> nihao: missing candidates for ✓ and ☁: %v", got)
	}
}

func TestRapidPrefixPriority(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		s := newService()
		defer func() {
			for _, f := range s.pending {
				f.cancel()
			}
			synctest.Wait()
		}()
		s.lookup = func(ctx context.Context, key string) []word {
			if key != "nihaoa" {
				<-ctx.Done()
				return nil
			}
			time.Sleep(35 * time.Millisecond)
			return []word{{"你好啊", key}, {"你号啊", key}}
		}
		for _, key := range []string{"niha", "nihao"} {
			s.query(request{Pinyin: key})
		}
		got := s.query(request{Pinyin: "nihaoa"})
		if len(got) != 2 || got[0].Text != "你好啊" {
			t.Fatalf("latest input lost: %v", got)
		}
		if _, ok := s.pending["niha"]; ok {
			t.Fatal("obsolete prefix retained")
		}
	})
}

func TestProgressiveQuery(t *testing.T) {
	for _, delay := range []time.Duration{15 * time.Millisecond, 90 * time.Millisecond} {
		synctest.Test(t, func(t *testing.T) {
			s := newService()
			s.lookup = func(_ context.Context, key string) []word {
				time.Sleep(delay)
				return []word{{"你好", key}, {"你号", key}}
			}
			start := time.Now()
			q := request{Pinyin: "nihao", Mode: "start"}
			if got := s.query(q); got != nil || !time.Now().Equal(start) {
				t.Fatal("start blocked")
			}
			q.Mode = "poll"
			if s.query(q) != nil || !time.Now().Equal(start) {
				t.Fatal("poll blocked")
			}
			if s.query(request{Pinyin: "nihaoa", Mode: "finish"}) != nil || len(s.pending) != 1 {
				t.Fatal("stale query")
			}
			q.Mode = "finish"
			got := s.query(q)
			if delay > 40*time.Millisecond {
				if got != nil || time.Since(start) != 40*time.Millisecond {
					t.Fatal("release budget")
				}
				time.Sleep(delay)
				q.Mode = "start"
				got = s.query(q)
			}
			if len(got) != 2 || got[0].Text != "你好" || len(s.pending) != 0 {
				t.Fatal("missing cached result")
			}
		})
	}
}
