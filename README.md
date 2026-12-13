# MoonNetting

持有净余额的积分平台或内部账本常遇到转移路径限制。MoonNetting 用有向通道、额度和每单位费用计算可行转移清单。无通道就不能直达，零余额节点可以中转。工具只做离线计算，不连接支付系统。

| 示例 | 限制 | 可核对的结果 |
|---|---|---|
| [reroute](examples/reroute.json) | A、B 分别付 5，C、D 分别收 5 | 先抢免费通道会花 45。改为 A→D 和 B→C，各 5，总费用 10 |
| [blocked](examples/blocked.json) | 应转 8，中转出口限 3，直达限 2 | 只能转 5，余 3，源侧 A、B，割容量 5 |
| [parallel](examples/parallel.json) | 同方向三个费率和限额 | 先用低费额度，总转移 6，费用 28 |

## 计算及审计

`settle(ledger)` 先最大化结清量，再最小化所有通道的 amount × fee 总和。accounts 的 balance 为负表示付出，正表示收取，合计必须为零。lanes 的 src、dst 为账户 ID，limit 为额度。费用作为独立目标计数，不从余额扣除。没有最低笔数或固定手续费目标。

用残量网络和势函数修正的 Dijkstra 寻找增广路，反向边允许撤回早先的选择。若结不清，可用 reachable 在原图中找出源侧到外部的受限通道。cut_capacity 还计入超级源点和汇点的跨割边，等于最大可结清量。remaining 只列非零差额。输出按输入通道顺序排列。

`audit(ledger, result)` 按同一通道顺序重建余额，检查限额、守恒、残余可达性、割和费用，再用 Bellman–Ford 排查可降低费用的负环。无须再次调用求解器。

账户 1–128 个，通道最多 1024 条，余额绝对值和额度各不超过 1000000，费率 0–1000，所有额度乘费率之和不超过 20 亿。超过 5000 次增广显式报错。整数单位由调用方统一。

## 安装与复核

MoonBit 0.10.15，Node.js 24。没有第三方运行时依赖，核心算法、输入校验和结果核算由 MoonBit 实现。MIT 许可。

```sh
moon add forey217/moonnetting@0.1.0
```

在使用方的 moon.pkg 导入 `"forey217/moonnetting"`。完整的 MoonBit 调用见 [api_test.mbt](api_test.mbt)。在本仓库根目录运行

```sh
moon test --target js --deny-warn
npm run verify
node scripts/cli.mjs examples/reroute.json
```

CLI 也可以用 `-` 从标准输入读取。成功返回 ok 与 result。把原始 input 和 result 的内容分别放进同一请求的 input、audit 字段即可复核，成功返回 true。失败返回 ok=false 和 error，进程退出码 2。所有数字使用整数，标识符区分大小写，长度为 1–128 个 UTF-16 单元。请求上限 300 万个 UTF-16 单元。

[独立校验](tests/oracle.test.mjs)在 Node 中从定义穷举 400 组固定种子小样本和三个示例的所有候选解，对比目标值。另测字段拼错、小数、伪造结果和非法输入。小规模对照不构成任意规模性能保证。
