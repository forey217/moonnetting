# MoonNetting

[![CI](https://github.com/forey217/moonnetting/actions/workflows/ci.yml/badge.svg)](https://github.com/forey217/moonnetting/actions/workflows/ci.yml) · [Mooncakes](https://mooncakes.io/docs/forey217/moonnetting@0.2.0) · [MIT](LICENSE) · [变更记录](CHANGELOG.md)

有 8 个单位要从 A 转到 C，直达通道最多走 2，经过 B 的出口最多走 3。现在能结清多少？把出口提高到 6 后，清单和费用怎样变化？

MoonNetting 接收账户净余额和有向通道，先最大化结清量，再降低按单位计收的总费用。它给出逐通道转移清单、未结余额和一份能复算的上限证明，也能比较多项额度调整。工具仅做离线规划，不接入支付系统。

## 运行第一个例子

使用 [MoonBit](https://www.moonbitlang.com/download/) `moonc 1.0.0-rc3+59b6157b9` 和配套 core。核心求解、比较和复核均用 MoonBit 实现，无第三方运行时依赖。JS 后端和命令行使用 Node.js 24。

```sh
git clone https://github.com/forey217/moonnetting.git
cd moonnetting
moon version --all
moon run cmd/demo --target js
```

[演示](cmd/demo/main.mbt)把 BC1 的额度从 3 调到 6，并独立复核调整前后的清单。预期输出为

```text
Settled 5 -> 8, fee 6 -> 12
AB0: 3 -> 6
BC1: 3 -> 6
```

## 在自己的项目中使用

在已有的 MoonBit 模块中运行 `moon add forey217/moonnetting@0.2.0`。新建示例目录 `cmd/demo`，把下面的内容放到该目录的 `moon.pkg`。

```moonbit
import {
  "forey217/moonnetting",
}

pkgtype(kind: "executable")
```

同目录的 `main.mbt` 可以这样写，然后运行 `moon run cmd/demo --target js`。

```moonbit
fn main {
  let ledger : @moonnetting.Ledger = {
    accounts: [{ id: "A", balance: -8 }, { id: "C", balance: 8 }],
    lanes: [{ id: "direct", src: "A", dst: "C", limit: 2, fee: 1 }],
  }
  let edits : Array[@moonnetting.LimitChange] = [{ lane: "direct", limit: 6 }]
  let report = @moonnetting.compare_limits(ledger, edits)
  @moonnetting.audit_comparison(ledger, edits, report)
  println(report.paid_delta()) // 4
  println(report.cost_delta()) // 4
}
```

## 读取和校验 JSON

在仓库根目录执行 `npm run build`，然后运行下面任意命令。`-` 或省略文件名时从标准输入读取。

```sh
node scripts/cli.mjs examples/reroute.json
node scripts/cli.mjs examples/blocked.json
node scripts/cli.mjs examples/expand.json
node scripts/cli.mjs examples/parallel.json
```

| 用例 | 可核对的结果 |
|---|---|
| [局部最便宜的陷阱](examples/reroute.json) | A、B 各付 5。抢先占用免费通道会花 45。撤销后选择 A→D、B→C，各转 5，费用 10 |
| [中转受限](examples/blocked.json) | 应转 8，能转 5，剩余 3。可达账户为 A、B，跨割通道 BC1 和 AC2 的容量为 3 和 2 |
| [扩容比较](examples/expand.json) | 提高 BC1 后多结清 3，费用增加 6，直达通道保持不变 |
| [并行通道](examples/parallel.json) | 同向三个费率，转移 6，费用 28 |

`input.accounts` 的 `balance` 为负表示付出，为正表示收取，合计必须为零。`input.lanes` 的 `src`、`dst` 是不同的账户 ID，`limit` 为非负额度，`fee` 为非负单位费用。只沿显式通道转移，支持中转、并行和反向通道。费用独立计数，不从余额中扣除。

| 顶层字段 | 库接口 | 结果 |
|---|---|---|
| `input` | `settle` | 返回 `transfers`、`remaining`、`paid`、`due`、`cost`、`reachable` 和 `cut_capacity` |
| `input, changes` | `compare_limits` | 返回调整前后两份清单、两侧割明细、`paid_delta`、`cost_delta` 和所有变化的通道 |
| `input, audit` | `audit` | 把原 `result` 放入 `audit`，通过时返回 true |
| `input, changes, audit` | `audit_comparison` | 把完整比较结果放入 `audit`，同时复核两个方案和全部变化 |

`changes` 用 `[{"lane":"BC1","limit":6}]` 表示绝对新额度，0 表示关闭。同一通道只能修改一次，不存在的通道会报错。`ledger.with_limits(changes)` 创建新账本。差额按修改后减修改前计算。`movements` 包括因改道而受影响的其他通道，未发生转移的方向记 0。清单按输入通道顺序排列。

CLI 成功返回 `{"ok":true,"result":...}`。输入错误返回 `ok=false` 和 `error`，退出码为 2。文件或构建错误退出码为 1。所有输入数值使用十进制整数记法，拒绝重复键、未知字段、小数和指数形式。请求上限为 300 万个 UTF-16 单元。

## 如何复核上限和费用

[求解器](network.mbt)以势函数修正边权，用 Dijkstra 寻找最短增广路。残量网络的反向边允许撤回之前的选择。最终从超级源点遍历仍有容量的边，得到 `reachable`。`explain_cut(ledger, result)` 会先审计，再拆出三组证明项。

1. 不在可达集合内的付款账户，计入原应付额。
2. 从可达集合指向外部的通道，计入原额度，包含已关闭的零容量通道。
3. 可达集合内的收款账户，计入原应收额。

三者之和等于已结清量。一条边已满并不保证扩容有收益。串联的两个出口都限 3 时，只提高第一个仍只能转 3。[比较用例](compare_test.mbt)还验证了这种情况。

[复核器](audit.mbt)从清单重建残量网络，独立检查出入守恒、额度、剩余余额、割容量和总费用。若仍有增广路或 Bellman–Ford 检出能降低费用的负环，则拒绝该清单。复核不重新调用求解器。相同结清量和总费用可能对应多个清单，模型不优化笔数或固定费用。

## 规格与测试

1–128 个账户，至多 1024 条通道。标识符区分大小写，长度 1–128 个 UTF-16 单元，不能为空白。余额绝对值与单条额度至多 1000000，单位费率 0–1000。超过 5000 次增广显式报错。`0.2.0` 起，MoonBit 的 `Settlement.cost` 类型为 `Int64`。JSON 仍使用数值，最大理论总费用 1,024,000,000,000 可精确表示。

```sh
moon fmt --check
moon check --target js --deny-warn
moon build --target js --release --deny-warn
moon test --target js --deny-warn
npm run verify
```

[CI](.github/workflows/ci.yml)另测 Wasm、Wasm GC、Linux native、JS release、公开接口和可运行示例。[独立程序](tests/oracle.test.mjs)穷举 400 组小网络及 600 组改动前后的小网络，核对结清量和费用，并逐项复算割及转移变化。[边界用例](settle_test.mbt)覆盖 128 个账户、1024 条通道、30 亿费用及伪造清单。
