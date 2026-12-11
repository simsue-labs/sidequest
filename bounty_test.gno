package sidequest

import (
	"chain"
	"chain/banker"
	"testing"

	"gno.land/p/nt/testutils/v0"
)

var (
	alice = testutils.TestAddress("alice") // poster
	bob   = testutils.TestAddress("bob")   // worker
	carol = testutils.TestAddress("carol") // reviewer
	dave  = testutils.TestAddress("dave")  // stranger
)

const goodHash = "9f2c1f4d6a8b0e3c5d7f9a1b2c4d6e8f0a2b4c6d8e0f2a4c6d8e0f2a4c6d8e0f"

func fund(addr address, amount int64) {
	testing.IssueCoins(addr, chain.Coins{{Denom, amount}})
}

// lock moves amount from addr into the realm as an attached send would.
func lock(cur realm, addr address, amount int64) {
	fund(addr, amount)
	testing.SetRealm(testing.NewUserRealm(addr))
	coins := chain.Coins{{Denom, amount}}
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(
		addr,
		chain.PackageAddress("gno.land/r/simsue/sidequest"),
		coins,
	)
	testing.SetOriginSend(coins)
}

func reset() { bounties = bounties[:0] }

func bal(addr address) int64 {
	return banker.NewReadonlyBanker().GetCoins(addr).AmountOf(Denom)
}

func expectPanic(t *testing.T, want string) {
	t.Helper()
	r := recover()
	if r == nil {
		t.Fatalf("expected panic %q, got none", want)
	}
	got := ""
	switch v := r.(type) {
	case string:
		got = v
	case error:
		got = v.Error()
	default:
		got = "non-string panic"
	}
	if !contains(got, want) {
		t.Fatalf("expected panic containing %q, got %q", want, got)
	}
}

func TestPostLocksTheReward(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 5_000_000)
	id := Post(cross(cur), "Fix the docs", "one page", "")
	if id != 1 || len(bounties) != 1 {
		t.Fatalf("want bounty 1, got %d (%d bounties)", id, len(bounties))
	}
	if bal(alice) != 0 {
		t.Fatalf("poster should have sent the reward, has %d", bal(alice))
	}
	x := getBounty(1)
	if x.Amount != 5_000_000 || x.State != Open || x.Poster != alice || x.Reviewer != alice {
		t.Fatalf("bad bounty: %+v", x)
	}
	if !contains(Render(""), "Fix the docs") {
		t.Fatal("the new bounty is not listed")
	}
}

func TestClaimThenAwardPaysTheWorker(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 5_000_000)
	Post(cross(cur), "Fix the docs", "one page", "")

	testing.SetRealm(testing.NewUserRealm(bob))
	n := ClaimBounty(cross(cur), 1, goodHash, "  sent the patch  ")
	if n != 1 || len(bounties[0].Claims) != 1 {
		t.Fatalf("claim not recorded: %d", n)
	}
	if c := bounties[0].Claims[0]; c.Worker != bob || c.Note != "sent the patch" || c.Hash != goodHash {
		t.Fatalf("bad claim: %+v", c)
	}

	testing.SetRealm(testing.NewUserRealm(alice))
	Award(cross(cur), 1, 1, "looks right")
	if got := bal(bob); got != 5_000_000 {
		t.Fatalf("worker should hold 5 GNOT, has %d", got)
	}
	if x := getBounty(1); x.State != Awarded || x.Awarded != bob {
		t.Fatalf("bad awarded bounty: %+v", x)
	}
}

func TestNamedReviewerAwards(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 4_000_000)
	Post(cross(cur), "Write a test", "", carol.String())

	testing.SetRealm(testing.NewUserRealm(dave))
	ClaimBounty(cross(cur), 1, goodHash, "added the test")

	testing.SetRealm(testing.NewUserRealm(carol))
	Award(cross(cur), 1, 1, "accepted")
	if got := bal(dave); got != 4_000_000 {
		t.Fatalf("worker should hold 4 GNOT, has %d", got)
	}
	if bounties[0].Reviewer != carol {
		t.Fatalf("reviewer should be carol")
	}
}

func TestCancelRefundsThePoster(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(bob))
	lock(cross(cur), bob, 3_000_000)
	Post(cross(cur), "Translate the page", "", "")

	testing.SetRealm(testing.NewUserRealm(bob))
	Cancel(cross(cur), 1, "no takers")
	if got := bal(bob); got != 3_000_000 {
		t.Fatalf("poster should be refunded, has %d", got)
	}
	if x := getBounty(1); x.State != Cancelled || x.Reason != "no takers" {
		t.Fatalf("bad cancelled bounty: %+v", x)
	}
}

func TestRulesRefuse(t *testing.T) {
	open := &Bounty{ID: 1, Poster: alice, Reviewer: carol, State: Open,
		Claims: []*Claim{{Worker: bob}}}
	closed := &Bounty{ID: 2, Poster: alice, Reviewer: alice, State: Awarded,
		Claims: []*Claim{{Worker: bob}}}

	func() {
		defer expectPanic(t, "bounty is awarded")
		checkClaim(closed, bob, goodHash, "again", 0)
	}()
	func() {
		defer expectPanic(t, "only the poster or the reviewer can award")
		checkAward(open, bob, 1)
	}()
	func() {
		defer expectPanic(t, "no such claim")
		checkAward(open, alice, 2)
	}()
	func() {
		defer expectPanic(t, "a claim exists")
		checkCancel(open, alice, "changed my mind")
	}()
	func() {
		defer expectPanic(t, "must be hex")
		checkClaim(open, bob, "not-hex-value-at-all", "note", 0)
	}()
	func() {
		defer expectPanic(t, "say what you delivered")
		checkClaim(open, bob, goodHash, "   ", 0)
	}()
	func() {
		defer expectPanic(t, "say what the bounty is for")
		checkPost("", "", "", alice, 1, 0)
	}()
	func() {
		defer expectPanic(t, "attach the reward")
		checkPost("t", "", "", alice, 0, 0)
	}()
	func() {
		defer expectPanic(t, "not a g1 address")
		checkPost("t", "", "nobody", alice, 1, 0)
	}()

	// the reviewer may cancel a bounty that has a claim
	if got := checkCancel(open, carol, "out of scope"); got != "out of scope" {
		t.Fatalf("reviewer cancel note: %q", got)
	}
}

func TestRenderShowsBoardAndBounty(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	lock(cross(cur), alice, 3_000_000)
	Post(cross(cur), "Fix the docs", "one page", "")
	home := Render("")
	if !contains(home, "Fix the docs") || !contains(home, "3.00") {
		t.Fatalf("home page missing the bounty: %q", home)
	}
	page := Render("bounty/1")
	if !contains(page, "Bounty 1") || !contains(page, "3.00 GNOT") {
		t.Fatalf("bounty page wrong: %q", page)
	}
	if !contains(Render("bounty/9"), "Not found") {
		t.Fatal("missing bounty should 404")
	}
	if !contains(Render("nope"), "Not found") {
		t.Fatal("unknown path should 404")
	}
}

func contains(s, sub string) bool {
	if sub == "" {
		return true
	}
	for i := 0; i+len(sub) <= len(s); i++ {
		if s[i:i+len(sub)] == sub {
			return true
		}
	}
	return false
}
