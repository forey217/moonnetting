///|
fn constrained() -> @moonnetting.Ledger {
  {
    accounts: [
      { id: "A", balance: -8, },
      { id: "B", balance: 0, },
      { id: "C", balance: 8, },
    ],
    lanes: [
      { id: "in", src: "A", dst: "B", limit: 8, fee: 1, },
      { id: "out", src: "B", dst: "C", limit: 3, fee: 1, },
      { id: "direct", src: "A", dst: "C", limit: 2, fee: 0, },
    ],
  }
}

///|
test "bottleneck expansion increases payment, reconciles both cuts and leaves input untouched" {
  let l = constrained()
  let r = @moonnetting.compare_limits(l, [{ lane: "out", limit: 6, }])
  @moonnetting.audit_comparison(l, r.changes, r)
  assert_true(l.lanes[1].limit == 3)
  assert_true(r.before.paid == 5 && r.before.cost == 6)
  assert_true(r.after.paid == 8 && r.after.cost == 12)
  assert_true(r.paid_delta() == 3 && r.cost_delta() == 6)
  assert_true(r.before_cut.total == 5 && r.after_cut.total == 8)
  assert_true(
    r.before_cut.lanes ==
    [{ id: "out", capacity: 3, }, { id: "direct", capacity: 2, }],
  )
  assert_true(r.after_cut.payers == [{ id: "A", capacity: 8, }])
  assert_true(
    r.movements ==
    [
      { lane: "in", before: 3, after: 6, },
      { lane: "out", before: 3, after: 6, },
    ],
  )
}

///|
test "a saturated lane can move the bottleneck without gaining a single unit" {
  let l = constrained().with_limits([{ lane: "in", limit: 3, }])
  let r = @moonnetting.compare_limits(l, [{ lane: "in", limit: 8, }])
  assert_true(r.paid_delta() == 0 && r.cost_delta() == 0 && r.movements == [])
  assert_true(
    r.before_cut.lanes[0].id == "in" && r.after_cut.lanes[0].id == "out",
  )
  @moonnetting.audit_comparison(l, r.changes, r)
}

///|
test "a cut can include virtual edges on both sides and zero-capacity lanes" {
  let l : @moonnetting.Ledger = {
    accounts: [
      { id: "A", balance: -5, },
      { id: "B", balance: -1, },
      { id: "C", balance: 2, },
      { id: "D", balance: 4, },
    ],
    lanes: [
      { id: "AC", src: "A", dst: "C", limit: 5, fee: 1, },
      { id: "BD", src: "B", dst: "D", limit: 1, fee: 0, },
      { id: "AD", src: "A", dst: "D", limit: 0, fee: 1, },
    ],
  }
  let p = @moonnetting.settle(l)
  let cut = @moonnetting.explain_cut(l, p)
  assert_true(p.reachable == ["A", "C"] && cut.total == 3)
  assert_true(cut.payers == [{ id: "B", capacity: 1, }])
  assert_true(cut.receivers == [{ id: "C", capacity: 2, }])
  assert_true(cut.lanes == [{ id: "AD", capacity: 0, }])
}

///|
test "changing two limits can reduce settlement or save fees with the same payment" {
  let l = constrained()
  let down = @moonnetting.compare_limits(l, [
    { lane: "out", limit: 1, },
    { lane: "direct", limit: 0, },
  ])
  assert_true(down.paid_delta() == -4 && down.cost_delta() == -4)
  let same = @moonnetting.compare_limits(l, [
    { lane: "out", limit: 0, },
    { lane: "direct", limit: 5, },
  ])
  assert_true(same.paid_delta() == 0 && same.cost_delta() == -6)
  @moonnetting.audit_comparison(l, same.changes, same)
}

///|
test "a change audit rejects stale proposals, forged movements and altered cuts" {
  let l = constrained()
  let r = @moonnetting.compare_limits(l, [{ lane: "out", limit: 6, }])
  for
    altered in [
      { ..r, movements: [], },
      { ..r, before_cut: r.after_cut, },
      { ..r, after: r.before, },
      { ..r, changes: [], },
    ] {
    let failed = try {
      @moonnetting.audit_comparison(l, r.changes, altered)
      false
    } catch {
      _ => true
    }
    assert_true(failed)
  }
  let invalid : Array[Array[@moonnetting.LimitChange]] = [
    [{ lane: "unknown", limit: 1, }],
    [{ lane: "in", limit: 1, }, { lane: "in", limit: 2, }],
    [{ lane: "out", limit: -1, }],
    [{ lane: "out", limit: 1000001, }],
  ]
  for edits in invalid {
    let failed = try {
      ignore(l.with_limits(edits))
      false
    } catch {
      _ => true
    }
    assert_true(failed && l.lanes[0].limit == 8)
  }
}
