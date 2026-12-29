///|
fn main {
  let ledger : @moonnetting.Ledger = {
    accounts: [
      { id: "A", balance: -8, },
      { id: "B", balance: 0, },
      { id: "C", balance: 8, },
    ],
    lanes: [
      { id: "AB0", src: "A", dst: "B", limit: 8, fee: 1, },
      { id: "BC1", src: "B", dst: "C", limit: 3, fee: 1, },
      { id: "AC2", src: "A", dst: "C", limit: 2, fee: 0, },
    ],
  }
  let changes : Array[@moonnetting.LimitChange] = [{ lane: "BC1", limit: 6, }]
  let report = @moonnetting.compare_limits(ledger, changes)
  @moonnetting.audit_comparison(ledger, changes, report)
  println(
    "Settled \{report.before.paid} -> \{report.after.paid}, fee \{report.before.cost} -> \{report.after.cost}",
  )
  for movement in report.movements {
    println("\{movement.lane}: \{movement.before} -> \{movement.after}")
  }
}
