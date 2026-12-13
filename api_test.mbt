///|
test "transit and a bottleneck cut" {
  let l : @moonnetting.Ledger = {
    accounts: [
      { id: "A", balance: -7, },
      { id: "B", balance: 0, },
      { id: "C", balance: 7, },
    ],
    lanes: [
      { id: "x", src: "A", dst: "B", limit: 7, fee: 2, },
      { id: "y", src: "B", dst: "C", limit: 4, fee: 1, },
    ],
  }
  let p = @moonnetting.settle(l)
  assert_true(
    p.paid == 4 &&
    p.cost == 12 &&
    p.cut_capacity == 4 &&
    p.remaining.length() == 2,
  )
  @moonnetting.audit(l, p)
}

///|
test "isolated accounts cannot be settled" {
  let l : @moonnetting.Ledger = {
    accounts: [{ id: "A", balance: -1, }, { id: "B", balance: 1, }],
    lanes: [],
  }
  let p = @moonnetting.settle(l)
  assert_true(p.paid == 0 && p.reachable == ["A"])
  @moonnetting.audit(l, p)
}
