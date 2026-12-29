///|
fn expensive_chain() -> @moonnetting.Ledger {
  {
    accounts: [
      { id: "A", balance: -1000000, },
      { id: "B", balance: 0, },
      { id: "C", balance: 0, },
      { id: "D", balance: 1000000, },
    ],
    lanes: [
      { id: "AB", src: "A", dst: "B", limit: 1000000, fee: 1000, },
      { id: "BC", src: "B", dst: "C", limit: 1000000, fee: 1000, },
      { id: "CD", src: "C", dst: "D", limit: 1000000, fee: 1000, },
    ],
  }
}

///|
test "fees above Int32 stay exact and unused capacity no longer prevents routing" {
  let l = expensive_chain()
  let full = @moonnetting.settle(l)
  assert_true(full.paid == 1000000 && full.cost == 3000000000)
  @moonnetting.audit(l, full)
  let small = {
    ..l,
    accounts: [
      { id: "A", balance: -1, },
      { id: "B", balance: 0, },
      { id: "C", balance: 0, },
      { id: "D", balance: 1, },
    ],
  }
  let p = @moonnetting.settle(small)
  assert_true(p.cost == 3000 && p.transfers.length() == 3)
  @moonnetting.audit(small, p)
}

///|
test "a reverse residual lane can undo a locally cheap first transfer" {
  let l : @moonnetting.Ledger = {
    accounts: [
      { id: "A", balance: -5, },
      { id: "B", balance: -5, },
      { id: "C", balance: 5, },
      { id: "D", balance: 5, },
    ],
    lanes: [
      { id: "AC", src: "A", dst: "C", limit: 5, fee: 0, },
      { id: "AD", src: "A", dst: "D", limit: 5, fee: 1, },
      { id: "BC", src: "B", dst: "C", limit: 5, fee: 1, },
      { id: "BD", src: "B", dst: "D", limit: 5, fee: 9, },
    ],
  }
  let p = @moonnetting.settle(l)
  assert_true(p.cost == 10 && p.paid == 10 && p.cut_capacity == 10)
  assert_true(
    p.transfers == [{ lane: "AD", amount: 5, }, { lane: "BC", amount: 5, }],
  )
  @moonnetting.audit(l, p)
  // This alternative settles the same amount and has a valid min-cut, but
  // leaves a negative-cost cycle in the residual graph.
  let costly = {
    ..p,
    cost: 45,
    transfers: [{ lane: "AC", amount: 5, }, { lane: "BD", amount: 5, }],
  }
  let rejected = try {
    @moonnetting.audit(l, costly)
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "parallel and antiparallel lanes respect IDs, fees, and residual reachability" {
  let l : @moonnetting.Ledger = {
    accounts: [{ id: "A", balance: -6, }, { id: "B", balance: 6, }],
    lanes: [
      { id: "slow", src: "A", dst: "B", limit: 3, fee: 5, },
      { id: "free", src: "A", dst: "B", limit: 2, fee: 0, },
      { id: "back", src: "B", dst: "A", limit: 6, fee: 0, },
    ],
  }
  let p = @moonnetting.settle(l)
  assert_true(p.paid == 5 && p.cost == 15 && p.reachable == ["A"])
  @moonnetting.audit(l, p)
  for
    q in [
      { ..p, reachable: [], },
      { ..p, cut_capacity: 0, },
      { ..p, cost: 0, },
      { ..p, remaining: [], },
      { ..p, transfers: [{ lane: "bad", amount: 1, }], },
      { ..p, transfers: [{ lane: "free", amount: 3, }], },
      {
        ..p,
        transfers: [{ lane: "slow", amount: 1, }, { lane: "slow", amount: 2, }],
      },
    ] {
    let rejected = try {
      @moonnetting.audit(l, q)
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "an augmentable empty result and a stranded transit balance fail audit" {
  let l = expensive_chain()
  let p = @moonnetting.settle(l)
  for
    q in [
      {
        ..p,
        paid: 0,
        cost: 0,
        transfers: [],
        remaining: l.accounts,
        cut_capacity: 0,
      },
      { ..p, transfers: [{ lane: "AB", amount: 1, }], },
    ] {
    let rejected = try {
      @moonnetting.audit(l, q)
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "128 accounts, maximum parallel lane count and a zero total ledger" {
  let accounts : Array[@moonnetting.Account] = Array::makei(128, i => {
    id: i.to_string(),
    balance: if i == 0 {
      -1024
    } else if i == 127 {
      1024
    } else {
      0
    },
  })
  let lanes : Array[@moonnetting.Lane] = Array::makei(1024, i => {
    id: i.to_string(),
    src: "0",
    dst: "127",
    limit: 1,
    fee: i % 2,
  })
  let l : @moonnetting.Ledger = { accounts, lanes, }
  let p = @moonnetting.settle(l)
  assert_true(p.paid == 1024 && p.cost == 512 && p.transfers.length() == 1024)
  @moonnetting.audit(l, p)
  let empty : @moonnetting.Ledger = {
    accounts: [{ id: "O", balance: 0, }],
    lanes: [],
  }
  let q = @moonnetting.settle(empty)
  assert_true(q.paid == 0 && q.due == 0 && q.transfers == [])
  @moonnetting.audit(empty, q)
}

///|
test "reject imbalance, invalid endpoints, duplicate identifiers and over-limit ledgers" {
  let s = expensive_chain()
  for
    l in [
      { ..s, accounts: [], },
      { ..s, accounts: [{ id: "x", balance: 1, }], },
      { ..s, accounts: [{ id: "x", balance: 1, }, { id: "x", balance: -1, }], },
      { ..s, lanes: [{ ..s.lanes[0], dst: "A", }], },
      { ..s, lanes: [{ ..s.lanes[0], dst: "?", }], },
      { ..s, lanes: [{ ..s.lanes[0], fee: 1001, }], },
      { ..s, lanes: [{ ..s.lanes[0], limit: -1, }], },
      { ..s, lanes: [s.lanes[0], s.lanes[0]], },
      { ..s, lanes: Array::make(1025, s.lanes[0]), },
    ] {
    let rejected = try {
      l.validate()
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}
