///|
fn execute(request : String) -> Json raise {
  guard parse_request(request) is Object(fields) &&
    fields.get("input") is Some(data) else {
    raise Bad("expected input")
  }
  guard fields.length() ==
    1 +
    (if fields.contains("audit") { 1 } else { 0 }) +
    (if fields.contains("changes") { 1 } else { 0 }) else {
    raise Bad("unexpected or conflicting option")
  }
  let input : Ledger = @json.from_json(data)
  guard data == input.to_json() else {
    raise Bad("unknown input field or noninteger")
  }
  if fields.get("changes") is Some(entries) {
    let changes : Array[LimitChange] = @json.from_json(entries)
    guard entries == @json.to_json(changes) else {
      raise Bad("unexpected limit change field")
    }
    if fields.get("audit") is Some(value) {
      let report : Comparison = @json.from_json(value)
      guard value == @json.to_json(report) else {
        raise Bad("inconsistent report fields or deltas")
      }
      audit_comparison(input, changes, report)
      return Json::boolean(true)
    }
    return @json.to_json(compare_limits(input, changes))
  }
  if fields.get("audit") is Some(value) {
    let plan : Settlement = @json.from_json(value)
    guard value == plan.to_json() else {
      raise Bad("unknown result field or noninteger")
    }
    audit(input, plan)
    return Json::boolean(true)
  }
  settle(input).to_json()
}

///|
pub fn run_json(request : String) -> String {
  try {
    let result = execute(request)
    Json::object(Map([("ok", Json::boolean(true)), ("result", result)])).stringify()
  } catch {
    e => {
      let message = match e {
        InputError::Bad(s) => s
        _ => "invalid JSON or field type"
      }
      Json::object(
        Map([("ok", Json::boolean(false)), ("error", Json::string(message))]),
      ).stringify()
    }
  }
}
