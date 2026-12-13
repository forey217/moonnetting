///|
pub suberror InputError {
  Bad(String)
}

///|
fn unique(ids : Array[String]) -> Map[String, Int32] raise InputError {
  let m : Map[String, Int32] = Map([])
  for i, id in ids {
    guard !id.trim().is_empty() && id.length() <= 128 && !m.contains(id) else {
      raise Bad("empty, long or repeated id " + id)
    }
    m[id] = i
  }
  m
}

///|
pub fn Ledger::validate(self : Ledger) -> Unit raise InputError {
  guard self.accounts.length() >= 1 &&
    self.accounts.length() <= 128 &&
    self.lanes.length() <= 1024 else {
    raise Bad("ledger size out of range")
  }
  let ids = unique(self.accounts.map(a => a.id))
  ignore(unique(self.lanes.map(l => l.id)))
  let mut balance = 0
  for a in self.accounts {
    guard a.balance >= -1000000 && a.balance <= 1000000 else {
      raise Bad("balance out of range " + a.id)
    }
    balance += a.balance
  }
  guard balance == 0 else { raise Bad("ledger does not balance") }
  let mut max_cost = 0
  for l in self.lanes {
    guard ids.contains(l.src) && ids.contains(l.dst) && l.src != l.dst else {
      raise Bad("invalid lane endpoints " + l.id)
    }
    guard l.limit >= 0 && l.limit <= 1000000 && l.fee >= 0 && l.fee <= 1000 else {
      raise Bad("bad lane fee or limit " + l.id)
    }
    guard l.limit * l.fee <= 2000000000 - max_cost else {
      raise Bad("combined fee bound overflows")
    }
    max_cost += l.limit * l.fee
  }
}
