# Changelog

## 0.2.0

- Compare simultaneous limit changes, explain all three cut terms and independently audit each proposed settlement.
- Compute actual fees in 64-bit arithmetic. A ledger with unused high-capacity lanes is no longer rejected for the sum of its nominal limits times fees.
- **Migration**. MoonBit callers storing `Settlement.cost` in an explicitly typed `Int32` should use `Int64`. JSON costs remain exact numeric integers within the supported ledger bounds.
- Traverse the final residual graph once. Reject ambiguous duplicate keys and non-integer numeric tokens at the JSON boundary.
- Verify the executable example, generated interfaces and release builds on MoonBit 1.0.0-rc3.

## 0.1.0

Initial constrained minimum-cost settlement, cut certificate and residual audit.
