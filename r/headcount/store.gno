package headcount

import (
	"strconv"
	"time"

	"gno.land/p/nt/avl/v0"
)

const (
	secondsPerDay = 86400

	// maxHops bounds the walk from the reporting realm up to the user.
	// A call chain deeper than this is not counted rather than guessed.
	maxHops = 16

	// maxLabels bounds the labels one realm can create, so a realm
	// cannot grow its own record without limit through Tag.
	maxLabels   = 12
	maxLabelLen = 24
)

// meter is everything Headcount knows about one realm.
type meter struct {
	path      string
	firstDay  int64 // day of the first counted call
	calls     int64
	returning int64     // users seen on two or more different days
	users     *avl.Tree // address -> visitor
	days      *avl.Tree // dayKey(day) -> dayStat
	labels    *avl.Tree // label -> int64 calls, nil until Tag is used
}

// visitor is one user of one realm.
type visitor struct {
	first int64 // day of first call
	last  int64 // day of latest call
	days  int64 // number of different days with a call
	calls int64
}

// dayStat is one UTC day of one realm.
type dayStat struct {
	calls  int64
	active int64 // users with a call on this day
	fresh  int64 // users whose first call was on this day
	// resting is the number of users whose latest call is on this day.
	// Each user is in exactly one day's resting count, so the users
	// active in any window of days is the sum of resting over that
	// window. This keeps rolling windows exact without per-day user
	// sets and without walking the user tree.
	resting int64
}

var meters = avl.NewTree() // realm pkgpath -> *meter

// today returns the current UTC day as days since the Unix epoch.
// Block time is the only clock a realm has.
func today() int64 {
	return time.Now().Unix() / secondsPerDay
}

// dayKey makes day numbers sort correctly as strings in an avl tree.
func dayKey(day int64) string {
	s := strconv.FormatInt(day, 10)
	for len(s) < 7 {
		s = "0" + s
	}
	return s
}

func newTree() *avl.Tree { return avl.NewTree() }

func getMeter(path string) *meter {
	v := meters.Get(path)
	if v == nil {
		return nil
	}
	return v.(*meter)
}

func (m *meter) day(day int64) dayStat {
	v := m.days.Get(dayKey(day))
	if v == nil {
		return dayStat{}
	}
	return v.(dayStat)
}

// record counts one call by user on day. It is the only place state
// changes, and it holds the invariants the read side relies on:
//
//	sum(day.fresh)   == users.Size()
//	sum(day.resting) == users.Size()
//	sum(day.calls)   == calls
func (m *meter) record(user address, day int64, label string) {
	key := user.String()
	d := m.day(day)
	d.calls++
	m.calls++

	raw := m.users.Get(key)
	if raw == nil {
		d.active++
		d.fresh++
		d.resting++
		m.users.Set(key, visitor{first: day, last: day, days: 1, calls: 1})
	} else {
		v := raw.(visitor)
		v.calls++
		if v.last != day {
			// First call of the day by a returning user: move the user's
			// resting place from the old day to this one.
			old := m.day(v.last)
			old.resting--
			m.days.Set(dayKey(v.last), old)
			d.resting++
			d.active++
			if v.days == 1 {
				m.returning++
			}
			v.days++
			v.last = day
		}
		m.users.Set(key, v)
	}
	m.days.Set(dayKey(day), d)

	if label != "" {
		if m.labels == nil {
			m.labels = avl.NewTree()
		}
		n := int64(0)
		if have := m.labels.Get(label); have != nil {
			n = have.(int64)
		} else if m.labels.Size() >= maxLabels {
			panic("headcount: a realm can use at most " + strconv.Itoa(maxLabels) + " labels")
		}
		m.labels.Set(label, n+1)
	}
}

// activeBetween returns the users with a call in [from, to], exactly.
func (m *meter) activeBetween(from, to int64) int64 {
	if from < m.firstDay {
		from = m.firstDay
	}
	var n int64
	// End key is exclusive in avl.Iterate.
	m.days.Iterate(dayKey(from), dayKey(to+1), func(_ string, v any) bool {
		n += v.(dayStat).resting
		return false
	})
	return n
}

// validLabel accepts short lowercase names: letters, digits, '-' and '_'.
// A fixed alphabet means labels are safe to print anywhere.
func validLabel(s string) bool {
	if len(s) == 0 || len(s) > maxLabelLen {
		return false
	}
	for i := 0; i < len(s); i++ {
		c := s[i]
		ok := (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_'
		if !ok {
			return false
		}
	}
	return true
}
