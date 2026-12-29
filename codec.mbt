///|
/// MoonBit normally encodes Int64 as a string. Preserve the 0.1 numeric
/// wire format. At most 1024 lanes × 1,000,000 units × 1,000 per unit fit
/// well inside the exact integer range of a JSON double.
#derive(FromJson, ToJson)
priv struct WireSettlement {
  transfers : Array[Transfer]
  remaining : Array[Account]
  paid : Int32
  due : Int32
  cost : Double
  reachable : Array[String]
  cut_capacity : Int32
}

///|
pub impl ToJson for Settlement with fn to_json(self) {
  let data : WireSettlement = {
    transfers: self.transfers,
    remaining: self.remaining,
    paid: self.paid,
    due: self.due,
    cost: self.cost.to_double(),
    reachable: self.reachable,
    cut_capacity: self.cut_capacity,
  }
  @json.to_json(data)
}

///|
pub impl @json.FromJson for Settlement with fn from_json(value, context) {
  let data : WireSettlement = @json.from_json(value, path=context)
  guard data.cost >= 0.0 &&
    data.cost <= 1024000000000.0 &&
    data.cost.trunc() == data.cost else {
    raise context
      .add_key("cost")
      .error("expected a nonnegative integer within the ledger fee bound")
  }
  {
    transfers: data.transfers,
    remaining: data.remaining,
    paid: data.paid,
    due: data.due,
    cost: data.cost.to_int64(),
    reachable: data.reachable,
    cut_capacity: data.cut_capacity,
  }
}
