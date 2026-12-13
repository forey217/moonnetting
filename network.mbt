///|
priv struct Edge {
  src : Int32
  dst : Int32
  fee : Int32
  mut cap : Int32
}

///|
priv struct Net {
  potential : Array[Int32]
  outgoing : Array[Array[Int32]]
  source : Int32
  sink : Int32
  edges : Array[Edge]
  ids : Map[String, Int32]
  due : Int32
}

///|
fn connect(
  edges : Array[Edge],
  src : Int32,
  dst : Int32,
  cap : Int32,
  fee : Int32,
) -> Unit {
  edges.push({ src, dst, fee, cap, })
  edges.push({ src: dst, dst: src, fee: -fee, cap: 0, })
}

///|
fn network(l : Ledger) -> Net raise InputError {
  l.validate()
  let ids = unique(l.accounts.map(a => a.id))
  let source = ids.length()
  let sink = source + 1
  let edges : Array[Edge] = []
  for lane in l.lanes {
    connect(edges, ids[lane.src], ids[lane.dst], lane.limit, lane.fee)
  }
  let mut due = 0
  for i, a in l.accounts {
    if a.balance < 0 {
      connect(edges, source, i, -a.balance, 0)
      due -= a.balance
    }
    if a.balance > 0 {
      connect(edges, i, sink, a.balance, 0)
    }
  }
  let outgoing : Array[Array[Int32]] = Array::makei(sink + 1, _ => [])
  for i, e in edges {
    outgoing[e.src].push(i)
  }
  {
    source,
    sink,
    edges,
    ids,
    due,
    potential: Array::make(sink + 1, 0),
    outgoing,
  }
}

///|
fn Net::send(self : Net, i : Int32, amount : Int32) -> Unit {
  self.edges[i].cap -= amount
  self.edges[i ^ 1].cap += amount
}

///|
fn Net::augment(self : Net) -> Bool raise InputError {
  let n = self.sink + 1
  let dist = Array::make(n, 1000000000)
  let prev = Array::make(n, -1)
  dist[self.source] = 0
  // Non-negative reduced costs allow Dijkstra even on reverse arcs.
  let done = Array::make(n, false)
  for j = 0; j < n; j = j + 1 {
    let mut u = -1
    for k = 0; k < n; k = k + 1 {
      if !done[k] && dist[k] < 1000000000 && (u < 0 || dist[k] < dist[u]) {
        u = k
      }
    }
    if u < 0 {
      break
    }
    done[u] = true
    for i in self.outgoing[u] {
      let e = self.edges[i]
      if e.cap == 0 {
        continue
      }
      let weight = e.fee + self.potential[u] - self.potential[e.dst]
      guard weight >= 0 else { raise Bad("invalid reduced cost") }
      if dist[u] + weight < dist[e.dst] {
        dist[e.dst] = dist[u] + weight
        prev[e.dst] = i
      }
    }
  }
  for i, d in dist {
    if done[i] {
      self.potential[i] += d
    }
  }
  if prev[self.sink] < 0 {
    return false
  }
  let mut at = self.sink
  let mut step = self.due
  let route : Array[Int32] = []
  while at != self.source {
    guard route.length() < n && prev[at] >= 0 else {
      raise Bad("invalid residual chain")
    }
    let i = prev[at]
    let e = self.edges[i]
    if e.cap < step {
      step = e.cap
    }
    route.push(i)
    at = e.src
  }
  for i in route {
    self.send(i, step)
  }
  true
}

///|
fn Net::result(self : Net, l : Ledger) -> Settlement raise InputError {
  let transfers : Array[Transfer] = []
  let left = l.accounts.map(a => a.balance)
  let mut cost = 0
  for i, lane in l.lanes {
    let amount = self.edges[2 * i + 1].cap
    if amount > 0 {
      transfers.push({ lane: lane.id, amount, })
      left[self.ids[lane.src]] += amount
      left[self.ids[lane.dst]] -= amount
      cost += lane.fee * amount
    }
  }
  let reach = Array::make(self.sink + 1, false)
  reach[self.source] = true
  for i = 0; i <= self.sink; i = i + 1 {
    for e in self.edges {
      if e.cap > 0 && reach[e.src] {
        reach[e.dst] = true
      }
    }
  }
  guard !reach[self.sink] else { raise Bad("payment can still be increased") }
  let reachable : Array[String] = []
  let remaining : Array[Account] = []
  let mut paid = self.due
  for i, b in left {
    let id = l.accounts[i].id
    if reach[i] {
      reachable.push(id)
    }
    if b != 0 {
      remaining.push({ id, balance: b, })
    }
    if b > 0 {
      paid -= b
    }
  }
  let mut cut_capacity = 0
  for i = 0; i < self.edges.length(); i = i + 2 {
    let e = self.edges[i]
    if reach[e.src] && !reach[e.dst] {
      cut_capacity += e.cap + self.edges[i + 1].cap
    }
  }
  { transfers, remaining, paid, due: self.due, cost, reachable, cut_capacity, }
}

///|
pub fn settle(l : Ledger) -> Settlement raise InputError {
  let net = network(l)
  let mut steps = 0
  while net.augment() {
    steps += 1
    guard steps <= 5000 else { raise Bad("routing step limit") }
  }
  net.result(l)
}
