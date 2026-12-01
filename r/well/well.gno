// Package well is a small example realm that uses Headcount.
package well

import (
	"gno.land/r/g1unc25ej2kxl7c26yqgvnxzwuwjctcjqll7nlyu/headcount"
)

var coins int

// Toss drops a coin in the well.
func Toss(cur realm) {
	headcount.Tag(cross(cur), "toss")
	coins++
}

// Peek looks into the well. It is counted too, under another label.
func Peek(cur realm) int {
	headcount.Tag(cross(cur), "peek")
	return coins
}
