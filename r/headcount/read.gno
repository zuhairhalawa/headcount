package headcount

// The functions in this file only read. Any realm can import Headcount
// and call them, and anyone can call them with a vm/qeval query. They
// return plain values, never pointers into Headcount's state.

// Has reports whether path has been counted at least once.
func Has(path string) bool {
	return getMeter(path) != nil
}

// Realms returns how many realms Headcount is counting.
func Realms() int {
	return meters.Size()
}

// Calls returns the number of counted calls of a realm.
func Calls(path string) int64 {
	m := getMeter(path)
	if m == nil {
		return 0
	}
	return m.calls
}

// Users returns the number of distinct users of a realm.
func Users(path string) int64 {
	m := getMeter(path)
	if m == nil {
		return 0
	}
	return int64(m.users.Size())
}

// Returning returns the users who called the realm on two or more
// different UTC days. A wallet made to press a button once never
// enters this number.
func Returning(path string) int64 {
	m := getMeter(path)
	if m == nil {
		return 0
	}
	return m.returning
}

// Active returns the distinct users with a call in the last days UTC
// days, today included. Active(path, 1) is today, Active(path, 30) is
// the usual "monthly active users". The result is exact.
func Active(path string, days int) int64 {
	m := getMeter(path)
	if m == nil || days < 1 {
		return 0
	}
	now := today()
	return m.activeBetween(now-int64(days)+1, now)
}

// Seen reports whether user has ever called the realm.
func Seen(path string, user address) bool {
	m := getMeter(path)
	if m == nil {
		return false
	}
	return m.users.Has(user.String())
}

// Visitor returns what Headcount knows about one user of a realm:
// the day of the first and latest call (days since the Unix epoch,
// UTC), the number of different days with a call, and the number of
// calls. ok is false if the user was never counted.
func Visitor(path string, user address) (first, last, days, calls int64, ok bool) {
	m := getMeter(path)
	if m == nil {
		return 0, 0, 0, 0, false
	}
	raw := m.users.Get(user.String())
	if raw == nil {
		return 0, 0, 0, 0, false
	}
	v := raw.(visitor)
	return v.first, v.last, v.days, v.calls, true
}

// Day returns one UTC day of a realm: calls, users active that day,
// and users seen for the first time that day.
func Day(path string, day int64) (calls, active, fresh int64) {
	m := getMeter(path)
	if m == nil {
		return 0, 0, 0
	}
	d := m.day(day)
	return d.calls, d.active, d.fresh
}

// FirstDay returns the day of a realm's first counted call, and false
// if the realm was never counted.
func FirstDay(path string) (int64, bool) {
	m := getMeter(path)
	if m == nil {
		return 0, false
	}
	return m.firstDay, true
}

// Today returns the current UTC day as Headcount counts it.
func Today() int64 {
	return today()
}

// LabelCalls returns the calls a realm counted under a label with Tag.
func LabelCalls(path, label string) int64 {
	m := getMeter(path)
	if m == nil || m.labels == nil {
		return 0
	}
	v := m.labels.Get(label)
	if v == nil {
		return 0
	}
	return v.(int64)
}
