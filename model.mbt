///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Account {
  id : String
  balance : Int32
}

///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Lane {
  id : String
  src : String
  dst : String
  limit : Int32
  fee : Int32
}

///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Ledger {
  accounts : Array[Account]
  lanes : Array[Lane]
}

///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Transfer {
  lane : String
  amount : Int32
}

///|
/// The fee total is 64-bit even when each lane is individually 32-bit.
#derive(Eq)
pub(all) struct Settlement {
  transfers : Array[Transfer]
  remaining : Array[Account]
  paid : Int32
  due : Int32
  cost : Int64
  reachable : Array[String]
  cut_capacity : Int32
}

///|
pub extend Account with Eq::{equal, not_equal}

///|
pub extend Account with ToJson::{to_json}

///|
pub extend Account with @json.FromJson::{from_json}

///|
pub extend Lane with Eq::{equal, not_equal}

///|
pub extend Lane with ToJson::{to_json}

///|
pub extend Lane with @json.FromJson::{from_json}

///|
pub extend Ledger with Eq::{equal, not_equal}

///|
pub extend Ledger with ToJson::{to_json}

///|
pub extend Ledger with @json.FromJson::{from_json}

///|
pub extend Transfer with Eq::{equal, not_equal}

///|
pub extend Transfer with ToJson::{to_json}

///|
pub extend Transfer with @json.FromJson::{from_json}

///|
pub extend Settlement with Eq::{equal, not_equal}

///|
pub extend Settlement with ToJson::{to_json}

///|
pub extend Settlement with @json.FromJson::{from_json}
