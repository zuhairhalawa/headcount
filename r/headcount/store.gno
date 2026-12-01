package headcount

import (
	"strconv"
	"time"

	"gno.land/p/nt/bptree/v0"
	"gno.land/p/nt/seqid/v0"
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

// meter is everything Headcount knows about one realm, apart from the
// per-user and per-day records, which live in the shared trees below.
type meter struct {
	id        string // short sortable id, the key prefix in the shared trees
	path      string
	firstDay  int64 // day of the first counted call
	calls     int64
	users     int64 // distinct users
	returning int64 // users seen on two or more different days
	labels    int   // labels in use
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
	// sets and without walking the user records.
	resting int64
}

// All state. Records of every realm share three B+ trees, keyed by the
// meter id, with the values packed into strings.
//
// Why this shape: measured on gno v1.8.0, a user stored as a struct in
// a per-realm avl tree costs about 2,500 bytes of storage deposit, and a
// realm's first call costs about 14,000 bytes if it has to create its
// own trees. In a shared B+ tree a leaf holds up to 32 records in one
// object and a string value is stored inside its leaf, so a new user
// costs about 700 bytes and a new realm only its meter.
var (
	meters   = bptree.NewBPTree32() // realm pkgpath -> *meter
	byID     = bptree.NewBPTree32() // meter id -> realm pkgpath
	visitors = bptree.NewBPTree32() // id + ":" + address -> packed visitor
	dayStats = bptree.NewBPTree32() // id + ":" + dayKey  -> packed dayStat
	labelled = bptree.NewBPTree32() // id + ":" + label   -> calls, as a decimal string
	nextID   seqid.ID
)

// today returns the current UTC day as days since the Unix epoch.
// Block time is the only clock a realm has.
func today() int64 {
	return time.Now().Unix() / secondsPerDay
}

// dayKey makes day numbers sort correctly as strings.
func dayKey(day int64) string {
	s := strconv.FormatInt(day, 10)
	for len(s) < 7 {
		s = "0" + s
	}
	return s
}

// span returns the key range holding every record of meter id.
// ';' is the byte after ':', so [id+":", id+";") is exactly that prefix.
func span(id string) (start, end string) {
	return id + ":", id + ";"
}

func getMeter(path string) *meter {
	v := meters.Get(path)
	if v == nil {
		return nil
	}
	return v.(*meter)
}

func openMeter(path string, day int64) *meter {
	m := &meter{id: nextID.Next().String(), path: path, firstDay: day}
	meters.Set(path, m)
	byID.Set(m.id, path)
	return m
}

// pack writes four counters as "a.b.c.d".
func pack(a, b, c, d int64) string {
	return strconv.FormatInt(a, 10) + "." + strconv.FormatInt(b, 10) + "." +
		strconv.FormatInt(c, 10) + "." + strconv.FormatInt(d, 10)
}

// unpack reads what pack wrote. The input is always our own output, so
// a malformed record is a bug in this package and panics.
func unpack(s string) (a, b, c, d int64) {
	var out [4]int64
	field := 0
	start := 0
	for i := 0; i <= len(s); i++ {
		if i < len(s) && s[i] != '.' {
			continue
		}
		if field == 4 {
			panic("headcount: corrupt record")
		}
		n, err := strconv.ParseInt(s[start:i], 10, 64)
		if err != nil {
			panic("headcount: corrupt record")
		}
		out[field] = n
		field++
		start = i + 1
	}
	if field != 4 {
		panic("headcount: corrupt record")
	}
	return out[0], out[1], out[2], out[3]
}

func (v visitor) pack() string { return pack(v.first, v.last, v.days, v.calls) }

func unpackVisitor(s string) visitor {
	a, b, c, d := unpack(s)
	return visitor{first: a, last: b, days: c, calls: d}
}

func (d dayStat) pack() string { return pack(d.calls, d.active, d.fresh, d.resting) }

func unpackDay(s string) dayStat {
	a, b, c, e := unpack(s)
	return dayStat{calls: a, active: b, fresh: c, resting: e}
}

func (m *meter) visitor(user address) (visitor, bool) {
	raw := visitors.Get(m.id + ":" + user.String())
	if raw == nil {
		return visitor{}, false
	}
	return unpackVisitor(raw.(string)), true
}

func (m *meter) setVisitor(user address, v visitor) {
	visitors.Set(m.id+":"+user.String(), v.pack())
}

func (m *meter) day(day int64) dayStat {
	raw := dayStats.Get(m.id + ":" + dayKey(day))
	if raw == nil {
		return dayStat{}
	}
	return unpackDay(raw.(string))
}

func (m *meter) setDay(day int64, d dayStat) {
	dayStats.Set(m.id+":"+dayKey(day), d.pack())
}

func (m *meter) labelCalls(label string) int64 {
	raw := labelled.Get(m.id + ":" + label)
	if raw == nil {
		return 0
	}
	n, err := strconv.ParseInt(raw.(string), 10, 64)
	if err != nil {
		panic("headcount: corrupt record")
	}
	return n
}

// record counts one call by user on day. It is the only place state
// changes, and it holds the invariants the read side relies on:
//
//	sum(day.fresh)   == users
//	sum(day.resting) == users
//	sum(day.calls)   == calls
func (m *meter) record(user address, day int64, label string) {
	// Check the label first so a refused call changes nothing.
	labelKey := ""
	labelCount := int64(0)
	if label != "" {
		labelKey = m.id + ":" + label
		labelCount = m.labelCalls(label)
		if labelCount == 0 {
			if m.labels >= maxLabels {
				panic("headcount: a realm can use at most " + strconv.Itoa(maxLabels) + " labels")
			}
			m.labels++
		}
	}

	d := m.day(day)
	d.calls++
	m.calls++

	v, known := m.visitor(user)
	if !known {
		v = visitor{first: day, last: day, days: 1}
		m.users++
		d.active++
		d.fresh++
		d.resting++
	} else if v.last != day {
		// First call of the day by a known user: move the user's resting
		// place from the old day to this one.
		old := m.day(v.last)
		old.resting--
		m.setDay(v.last, old)
		d.resting++
		d.active++
		if v.days == 1 {
			m.returning++
		}
		v.days++
		v.last = day
	}
	v.calls++
	m.setVisitor(user, v)
	m.setDay(day, d)

	if label != "" {
		labelled.Set(labelKey, strconv.FormatInt(labelCount+1, 10))
	}
}

// activeBetween returns the users with a call in [from, to], exactly.
func (m *meter) activeBetween(from, to int64) int64 {
	if from < m.firstDay {
		from = m.firstDay
	}
	if to < from {
		return 0
	}
	var n int64
	// The end key is exclusive.
	dayStats.Iterate(m.id+":"+dayKey(from), m.id+":"+dayKey(to+1), func(_ string, v any) bool {
		n += unpackDay(v.(string)).resting
		return false
	})
	return n
}

// validLabel accepts short lowercase names: letters, digits, '-' and '_'.
// A fixed alphabet means labels are safe to print anywhere and can never
// contain the ':' that separates key parts.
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
