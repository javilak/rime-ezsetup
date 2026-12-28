package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"io"
	"net/http"
	"regexp"
	"strings"
	"time"
	"unicode/utf16"
)

type request struct {
	Health  bool
	Mode    string
	Pinyin  string
	Timeout *float64
}

type word struct {
	Text   string `json:"text"`
	Pinyin string `json:"pinyin"`
}

func payload(input string) []byte {
	data := []byte{byte(len(input) + 10), 0, 5, 0, 0, 0, 0, 1, byte(len(input))}
	data = append(data, input...)
	var checksum byte
	for _, b := range data {
		checksum ^= b
	}
	return append(data, checksum)
}

func parse(data []byte, input string) []word {
	if len(data) < 22 {
		return nil
	}
	count := int(binary.LittleEndian.Uint16(data[18:]))
	if count < 1 || count > 32 {
		return nil
	}
	data = data[20:]
	// Each candidate contains three length-prefixed fields and a trailing byte.
	var words []word
	for i := 0; i < count && len(words) < 5; i++ {
		var text []byte
		for field := 0; field < 3; field++ {
			if len(data) < 2 {
				return nil
			}
			n := int(binary.LittleEndian.Uint16(data))
			data = data[2:]
			if len(data) < n {
				return nil
			}
			if field == 0 {
				text = data[:n]
			}
			data = data[n:]
		}
		if len(data) == 0 || len(text)%2 != 0 {
			return nil
		}
		data = data[1:]
		if len(text) == 0 {
			continue
		}
		units := make([]uint16, len(text)/2)
		for i := range units {
			units[i] = binary.LittleEndian.Uint16(text[2*i:])
		}
		words = append(words, word{string(utf16.Decode(units)), input})
	}
	return words
}

var client = &http.Client{CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}

func fetch(ctx context.Context, input string) []word {
	const url = "https://shouji.sogou.com/web_ime/mobile.php?durtot=0&h=000000000000000&r=store_mf_wandoujia&v=3.7"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(payload(input)))
	if err != nil {
		return nil
	}
	req.Header.Set("User-Agent", "Mozilla/5.0")
	req.Header.Set("Content-Type", "application/octet-stream")
	resp, err := client.Do(req)
	if err != nil {
		return nil
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil
	}
	data, err := io.ReadAll(io.LimitReader(resp.Body, 65537))
	if err != nil || len(data) > 65536 {
		return nil
	}
	return parse(data, input)
}

type result struct {
	words   []word
	expires time.Time
}

// Only the pipe loop owns these maps. A buffered channel lets a late fetch finish independently.
type flight struct {
	done   chan result
	cancel context.CancelFunc
}

type service struct {
	lastKey                string
	cache                  map[string]result
	pending                map[string]flight
	lastInput, lastRequest time.Time
	lookup                 func(context.Context, string) []word
}

func newService() *service {
	return &service{cache: make(map[string]result), pending: make(map[string]flight), lookup: fetch}
}

func (s *service) collect(key string, r result) []word {
	delete(s.pending, key)
	if len(r.words) == 0 || !time.Now().Before(r.expires) {
		return nil
	}
	if len(s.cache) >= 128 {
		oldest := ""
		for k, item := range s.cache {
			if oldest == "" || item.expires.Before(s.cache[oldest].expires) {
				oldest = k
			}
		}
		delete(s.cache, oldest)
	}
	s.cache[key] = r
	return r.words
}

var valid = regexp.MustCompile("^[a-z]{4,64}$")

func budget(length int, interval time.Duration) time.Duration {
	if interval < 90*time.Millisecond {
		return 40 * time.Millisecond
	}
	if length >= 16 {
		return 55 * time.Millisecond
	}
	return 28 * time.Millisecond
}

func (s *service) query(q request) []word {
	key := q.Pinyin
	if !valid.MatchString(key) {
		return nil
	}
	for k, ch := range s.pending {
		select {
		case r := <-ch.done:
			s.collect(k, r)
		default:
		}
	}
	now := time.Now()
	if q.Mode == "poll" || q.Mode == "finish" {
		if item, ok := s.cache[key]; ok && now.Before(item.expires) {
			return item.words
		}
		if ch, ok := s.pending[key]; ok && q.Mode == "finish" {
			select {
			case r := <-ch.done:
				return s.collect(key, r)
			case <-time.After(40 * time.Millisecond):
			}
		}
		return nil
	}
	wait := budget(len(key), now.Sub(s.lastInput))
	continuation := s.lastKey != "" && strings.HasPrefix(key, s.lastKey) && key != s.lastKey
	s.lastInput, s.lastKey = now, key
	if item, ok := s.cache[key]; ok {
		if now.Before(item.expires) {
			return item.words
		}
		delete(s.cache, key)
	}
	if q.Mode == "start" {
		wait = 2 * time.Millisecond
	}
	deadline := time.After(wait)
	ch, found := s.pending[key]
	if !found {
		if !continuation && now.Sub(s.lastRequest) < 60*time.Millisecond {
			return nil
		}
		// Retire the shortest obsolete prefix before starting another HTTP request.
		if len(s.pending) >= 2 {
			stale := ""
			for prefix := range s.pending {
				if strings.HasPrefix(key, prefix) && (stale == "" || len(prefix) < len(stale)) {
					stale = prefix
				}
			}
			if stale == "" {
				return nil
			}
			old := s.pending[stale]
			old.cancel()
			select {
			case r := <-old.done:
				s.collect(stale, r)
			case <-deadline:
				return nil
			}
		}
		seconds := 0.18
		if q.Timeout != nil {
			seconds = min(0.25, max(0.05, *q.Timeout))
		}
		s.lastRequest = now
		ctx, cancel := context.WithTimeout(context.Background(), time.Duration(seconds*float64(time.Second)))
		ch = flight{make(chan result, 1), cancel}
		s.pending[key] = ch
		go func() {
			defer cancel()
			words := s.lookup(ctx, key)
			ch.done <- result{words, time.Now().Add(time.Minute)}
		}()
	}
	if q.Mode == "start" {
		return nil
	}
	select {
	case r := <-ch.done:
		return s.collect(key, r)
	case <-deadline:
		return nil
	}
}
