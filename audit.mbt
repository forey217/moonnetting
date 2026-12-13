///|
/// Rebuild the residual network without solving again. A matching cut proves
/// maximum flow. No negative residual cycle proves minimum fee at that flow.
pub fn audit(l : Ledger, p : Settlement) -> Unit raise InputError {
  let net = network(l)
  let idx = unique(l.lanes.map(e => e.id))
  ignore(unique(p.transfers.map(t => t.lane)))
  let left = l.accounts.map(a => a.balance)
  for t in p.transfers {
    guard idx.get(t.lane) is Some(i) &&
      t.amount > 0 &&
      t.amount <= l.lanes[i].limit else {
      raise Bad("unknown or overdrawn lane " + t.lane)
    }
    let e = net.edges[2 * i]
    net.send(2 * i, t.amount)
    left[e.src] += t.amount
    left[e.dst] -= t.amount
  }
  for i = l.lanes.length() * 2; i < net.edges.length(); i = i + 2 {
    let e = net.edges[i]
    let unpaid = if e.src == net.source { -left[e.dst] } else { left[e.src] }
    guard unpaid >= 0 && unpaid <= e.cap else {
      raise Bad("violates account bounds")
    }
    net.send(i, e.cap - unpaid)
  }
  for i, a in l.accounts {
    guard a.balance != 0 || left[i] == 0 else {
      raise Bad("unbalanced transit " + a.id)
    }
  }
  let actual = net.result(l)
  guard p == actual && p.paid == p.cut_capacity else {
    raise Bad("ledger or cut mismatch")
  }
  let d = Array::make(net.sink + 1, 0)
  for pass = 0; pass <= net.sink; pass = pass + 1 {
    let mut changed = false
    for e in net.edges {
      if e.cap > 0 && d[e.src] + e.fee < d[e.dst] {
        d[e.dst] = d[e.src] + e.fee
        changed = true
      }
    }
    if !changed {
      return
    }
  }
  raise Bad("cheaper residual cycle")
}
