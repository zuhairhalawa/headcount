package headcount

import (
	"chain"
	"strconv"
)

// Hit counts one call for the realm that calls it.
//
//	func Play(cur realm) {
//		headcount.Hit(cross(cur))
//		...
//	}
func Hit(cur realm) {
	count(cur, "")
}

// Tag counts one call like Hit and also adds it to a named group, so a
// realm can see which of its functions people use. Labels are 1 to 24
// characters from a-z, 0-9, '-' and '_'. A realm can use up to 12.
func Tag(cur realm, label string) {
	if !validLabel(label) {
		panic("headcount: label must be 1-24 characters of a-z, 0-9, - or _")
	}
	count(cur, label)
}

func count(cur realm, label string) {
	src := cur.Previous()
	if !src.IsCode() {
		panic("headcount: call Hit from inside a realm function, not from a wallet")
	}

	// Walk up the call chain to the user who started it. The chain is
	// built by the VM; nothing in it comes from an argument.
	who := src.Previous()
	for hops := 0; !who.IsUser(); hops++ {
		if hops == maxHops {
			panic("headcount: call chain too deep to find the user")
		}
		who = who.Previous()
	}

	path := src.PkgPath()
	m := getMeter(path)
	day := today()
	if m == nil {
		m = &meter{path: path, firstDay: day, users: newTree(), days: newTree()}
		meters.Set(path, m)
		chain.Emit("MeterOpened", "realm", path)
	}
	before := m.users.Size()
	m.record(who.Address(), day, label)
	if m.users.Size() != before {
		chain.Emit("NewUser", "realm", path, "user", who.Address().String(), "users", strconv.Itoa(m.users.Size()))
	}
}
