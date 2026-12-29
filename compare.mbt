///|
/// An absolute replacement of one capacity. Zero closes the lane.
#derive(FromJson, ToJson, Eq)
pub(all) struct LimitChange {
  lane : String
  limit : Int32
}

///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Capacity {
  id : String
  capacity : Int32
}

///|
/// The three terms of the source-side cut. Payers outside and receivers
/// inside the reachable set account for the two virtual edge families.
#derive(FromJson, ToJson, Eq)
pub(all) struct Cut {
  payers : Array[Capacity]
  lanes : Array[Capacity]
  receivers : Array[Capacity]
  total : Int32
}

///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Movement {
  lane : String
  before : Int32
  after : Int32
}

///|
/// Two independently auditable optima. Movements follow the original lane order.
#derive(FromJson, Eq)
pub(all) struct Comparison {
  changes : Array[LimitChange]
  before : Settlement
  after : Settlement
  before_cut : Cut
  after_cut : Cut
  movements : Array[Movement]
}

///|
pub fn Comparison::paid_delta(self : Comparison) -> Int32 {
  self.after.paid - self.before.paid
}

///|
pub fn Comparison::cost_delta(self : Comparison) -> Int64 {
  self.after.cost - self.before.cost
}

///|
pub impl ToJson for Comparison with fn to_json(self) {
  Json::object(
    Map([
      ("changes", @json.to_json(self.changes)),
      ("before", self.before.to_json()),
      ("after", self.after.to_json()),
      ("before_cut", @json.to_json(self.before_cut)),
      ("after_cut", @json.to_json(self.after_cut)),
      ("movements", @json.to_json(self.movements)),
      ("paid_delta", Json::number(self.paid_delta().to_double())),
      ("cost_delta", Json::number(self.cost_delta().to_double())),
    ]),
  )
}

///|
/// Validate all changes before exposing a modified copy. No in-place update.
pub fn Ledger::with_limits(
  self : Ledger,
  changes : Array[LimitChange],
) -> Ledger raise InputError {
  self.validate()
  guard changes.length() <= self.lanes.length() else {
    raise Bad("too many changes")
  }
  let ids = unique(self.lanes.map(lane => lane.id))
  ignore(unique(changes.map(change => change.lane)))
  let lanes = self.lanes.copy()
  for change in changes {
    guard ids.get(change.lane) is Some(i) else {
      raise Bad("unknown lane " + change.lane)
    }
    guard change.limit >= 0 && change.limit <= 1000000 else {
      raise Bad("bad limit for " + change.lane)
    }
    lanes[i] = { ..lanes[i], limit: change.limit, }
  }
  { ..self, lanes, }
}

///|
fn cut_of(l : Ledger, p : Settlement) -> Cut raise InputError {
  let source = unique(p.reachable)
  let payers : Array[Capacity] = []
  let lanes : Array[Capacity] = []
  let receivers : Array[Capacity] = []
  let mut total = 0
  for a in l.accounts {
    if a.balance < 0 && !source.contains(a.id) {
      payers.push({ id: a.id, capacity: -a.balance, })
      total -= a.balance
    } else if a.balance > 0 && source.contains(a.id) {
      receivers.push({ id: a.id, capacity: a.balance, })
      total += a.balance
    }
  }
  for lane in l.lanes {
    if source.contains(lane.src) && !source.contains(lane.dst) {
      lanes.push({ id: lane.id, capacity: lane.limit, })
      total += lane.limit
    }
  }
  guard total == p.paid && total == p.cut_capacity else {
    raise Bad("invalid cut contributions")
  }
  { payers, lanes, receivers, total, }
}

///|
/// Audit the supplied settlement and explain all terms of its cut.
pub fn explain_cut(l : Ledger, p : Settlement) -> Cut raise InputError {
  audit(l, p)
  cut_of(l, p)
}

///|
fn amounts(p : Settlement) -> Map[String, Int32] {
  let m : Map[String, Int32] = Map([])
  for t in p.transfers {
    m[t.lane] = t.amount
  }
  m
}

///|
fn describe_change(
  l : Ledger,
  revised : Ledger,
  changes : Array[LimitChange],
  before : Settlement,
  after : Settlement,
) -> Comparison raise InputError {
  let old = amounts(before)
  let next = amounts(after)
  let movements : Array[Movement] = []
  for lane in l.lanes {
    let a = old.get(lane.id).unwrap_or(0)
    let b = next.get(lane.id).unwrap_or(0)
    if a != b {
      movements.push({ lane: lane.id, before: a, after: b, })
    }
  }
  {
    changes: changes.copy(),
    before,
    after,
    before_cut: cut_of(l, before),
    after_cut: cut_of(revised, after),
    movements,
  }
}

///|
/// Re-solve the modified graph. A saturated crossing edge need not be
/// sufficient on its own to increase payment.
pub fn compare_limits(
  l : Ledger,
  changes : Array[LimitChange],
) -> Comparison raise InputError {
  let revised = l.with_limits(changes)
  let before = settle(l)
  let after = settle(revised)
  describe_change(l, revised, changes, before, after)
}

///|
/// Rebuild both residual graphs and recompute the change report without
/// calling settle. A report cannot silently substitute another intervention.
pub fn audit_comparison(
  l : Ledger,
  changes : Array[LimitChange],
  report : Comparison,
) -> Unit raise InputError {
  let revised = l.with_limits(changes)
  audit(l, report.before)
  audit(revised, report.after)
  guard describe_change(l, revised, changes, report.before, report.after) ==
    report else {
    raise Bad("change report mismatch")
  }
}
