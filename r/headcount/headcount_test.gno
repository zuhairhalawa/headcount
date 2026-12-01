package headcount

import (
	"strconv"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

// The tests drive meter.record directly with chosen days, because the
// day is the one input a test cannot set through Hit. Hit itself, with
// real call chains, is covered by the filetests in ./filetests.

var (
	alice = testutils.TestAddress("alice")
	bob   = testutils.TestAddress("bob")
	carol = testutils.TestAddress("carol")
)

var testMeters int

// newMeter opens a meter under a path no other test uses.
func newMeter() *meter {
	testMeters++
	return openMeter("gno.land/r/test/m"+strconv.Itoa(testMeters), 100)
}

func TestRecordFirstCall(t *testing.T) {
	m := newMeter()
	m.record(alice, 100, "")

	uassert.Equal(t, int64(1), m.calls)
	uassert.Equal(t, int64(1), m.users)
	uassert.Equal(t, int64(0), m.returning)
	d := m.day(100)
	uassert.Equal(t, int64(1), d.calls)
	uassert.Equal(t, int64(1), d.active)
	uassert.Equal(t, int64(1), d.fresh)
	uassert.Equal(t, int64(1), d.resting)
}

func TestSameUserSameDayIsOneUser(t *testing.T) {
	m := newMeter()
	for i := 0; i < 5; i++ {
		m.record(alice, 100, "")
	}
	uassert.Equal(t, int64(5), m.calls)
	uassert.Equal(t, int64(1), m.users)
	d := m.day(100)
	uassert.Equal(t, int64(5), d.calls)
	uassert.Equal(t, int64(1), d.active, "five calls, one active user")
	uassert.Equal(t, int64(0), m.returning, "same day is not a return")
}

func TestReturningCountsOncePerUser(t *testing.T) {
	m := newMeter()
	m.record(alice, 100, "")
	m.record(alice, 101, "")
	m.record(alice, 102, "")
	m.record(bob, 102, "")

	uassert.Equal(t, int64(1), m.returning, "alice returned, bob did not")
	uassert.Equal(t, int64(2), m.day(102).active)
	uassert.Equal(t, int64(1), m.day(102).fresh)
}

func TestRestingMovesWithTheUser(t *testing.T) {
	m := newMeter()
	m.record(alice, 100, "")
	m.record(bob, 100, "")
	uassert.Equal(t, int64(2), m.day(100).resting)

	m.record(alice, 105, "")
	uassert.Equal(t, int64(1), m.day(100).resting, "alice left day 100")
	uassert.Equal(t, int64(1), m.day(105).resting, "and rests on day 105")
}

func TestActiveWindowIsExact(t *testing.T) {
	m := newMeter()
	m.record(alice, 100, "") // only day 100
	m.record(bob, 100, "")
	m.record(bob, 110, "") // back on day 110
	m.record(carol, 120, "")

	uassert.Equal(t, int64(3), m.activeBetween(100, 120))
	uassert.Equal(t, int64(2), m.activeBetween(101, 120), "alice was last seen before the window")
	uassert.Equal(t, int64(1), m.activeBetween(111, 120))
	uassert.Equal(t, int64(1), m.activeBetween(120, 120))
	uassert.Equal(t, int64(0), m.activeBetween(121, 130))
	uassert.Equal(t, int64(3), m.activeBetween(0, 999), "window wider than history")
}

// The read side trusts three sums. Check them after a mixed history.
func TestInvariants(t *testing.T) {
	m := newMeter()
	people := []address{alice, bob, carol}
	// A fixed, uneven pattern: user i calls on day d when (d*7+i*3)%4 != 0.
	for d := int64(100); d < 140; d++ {
		for i, p := range people {
			if (int(d)*7+i*3)%4 != 0 {
				m.record(p, d, "")
				if i == 0 {
					m.record(p, d, "") // alice calls twice
				}
			}
		}
	}

	var calls, fresh, resting int64
	start, end := span(m.id)
	dayStats.Iterate(start, end, func(_ string, v any) bool {
		d := unpackDay(v.(string))
		calls += d.calls
		fresh += d.fresh
		resting += d.resting
		if d.active > int64(len(people)) || d.resting < 0 {
			t.Fatalf("impossible day record: %d active, %d resting", d.active, d.resting)
		}
		return false
	})
	users := m.users
	uassert.Equal(t, m.calls, calls, "sum of daily calls")
	uassert.Equal(t, users, fresh, "every user is fresh exactly once")
	uassert.Equal(t, users, resting, "every user rests on exactly one day")
	uassert.Equal(t, users, m.returning, "all three came back")
}

func TestLabels(t *testing.T) {
	m := newMeter()
	m.record(alice, 100, "play")
	m.record(alice, 100, "play")
	m.record(bob, 100, "claim")
	m.record(bob, 100, "")

	uassert.Equal(t, int64(2), m.labelCalls("play"))
	uassert.Equal(t, int64(1), m.labelCalls("claim"))
	uassert.Equal(t, int64(0), m.labelCalls("never"))
	uassert.Equal(t, int64(4), m.calls, "labelled calls are calls too")
}

func TestLabelLimit(t *testing.T) {
	m := newMeter()
	names := []string{"a1", "a2", "a3", "a4", "a5", "a6", "a7", "a8", "a9", "b1", "b2", "b3"}
	for _, n := range names {
		m.record(alice, 100, n)
	}
	m.record(alice, 100, "a1") // an existing label still works at the limit

	defer func() {
		if recover() == nil {
			t.Fatalf("a 13th label must be refused")
		}
		uassert.Equal(t, 12, m.labels)
		uassert.Equal(t, int64(13), m.calls, "the refused call must not be counted")
	}()
	m.record(alice, 100, "one-too-many")
}

func TestValidLabel(t *testing.T) {
	good := []string{"a", "play", "claim-reward", "step_2", "abcdefghijklmnopqrstuvwx"}
	bad := []string{"", "Play", "two words", "a/b", "<b>", "é", "abcdefghijklmnopqrstuvwxy", "a|b", "a\nb"}
	for _, s := range good {
		uassert.True(t, validLabel(s), s)
	}
	for _, s := range bad {
		uassert.False(t, validLabel(s), s)
	}
}

func TestDayKeySorts(t *testing.T) {
	uassert.Equal(t, "0020789", dayKey(20789))
	uassert.True(t, dayKey(9999) < dayKey(10000), "keys must sort like the numbers")
	uassert.True(t, dayKey(20789) < dayKey(20790))
}

func TestPackRoundTrip(t *testing.T) {
	cases := [][4]int64{{0, 0, 0, 0}, {20789, 20790, 2, 17}, {1, 22, 333, 4444}, {9223372036854775807, 0, 1, 0}}
	for _, c := range cases {
		a, b, cc, d := unpack(pack(c[0], c[1], c[2], c[3]))
		uassert.Equal(t, c[0], a)
		uassert.Equal(t, c[1], b)
		uassert.Equal(t, c[2], cc)
		uassert.Equal(t, c[3], d)
	}
	uassert.Equal(t, "20789.20790.2.17", pack(20789, 20790, 2, 17))
}

func TestUnpackRejectsDamage(t *testing.T) {
	for _, bad := range []string{"", "1.2.3", "1.2.3.4.5", "1..3.4", "a.b.c.d", "1.2.3."} {
		func() {
			defer func() {
				if recover() == nil {
					t.Fatalf("unpack(%q) must panic", bad)
				}
			}()
			unpack(bad)
		}()
	}
}

// Two realms share the trees. Their records must never mix.
func TestMetersDoNotMix(t *testing.T) {
	a, b := newMeter(), newMeter()
	a.record(alice, 100, "x")
	a.record(bob, 101, "")
	b.record(alice, 100, "")

	uassert.Equal(t, int64(2), a.users)
	uassert.Equal(t, int64(1), b.users)
	uassert.Equal(t, int64(2), a.activeBetween(0, 999))
	uassert.Equal(t, int64(1), b.activeBetween(0, 999))
	uassert.Equal(t, int64(0), b.labelCalls("x"))
	_, bobInB := b.visitor(bob)
	uassert.False(t, bobInB)

	var rows int
	start, end := span(a.id)
	visitors.Iterate(start, end, func(_ string, _ any) bool { rows++; return false })
	uassert.Equal(t, 2, rows, "span covers exactly one meter")
}
