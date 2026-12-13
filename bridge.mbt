///|
fn execute(request : String) -> Json raise {
  guard request.length() <= 3000000 else { raise Bad("request too large") }
  guard @json.parse(request) is Object(fields) &&
    fields.get("input") is Some(data) else {
    raise Bad("expected input")
  }
  guard fields.length() == 1 ||
    (fields.length() == 2 && fields.contains("audit")) else {
    raise Bad("unexpected or conflicting option")
  }
  let input : Ledger = @json.from_json(data)
  guard data == input.to_json() else {
    raise Bad("unknown input field or noninteger")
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
