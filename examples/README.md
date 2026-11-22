# Examples

Runnable reference projects for the protected SDK workflow.

| Example | Purpose | Start here |
| --- | --- | --- |
| [`basic_sdk`](./basic_sdk) | Public API + private implementation, protected kernel build | [README](./basic_sdk/README.md) |
| [`consumer_app`](./consumer_app) | Flutter app consuming the protected SDK | [README](./consumer_app/README.md) |
| [`server_side_sdk`](./server_side_sdk) | Thin protected client with heavy logic on the vendor server | [README](./server_side_sdk/README.md) |
| [`licensing`](./licensing) | Optional signed-token license client/server | [README](./licensing) and [docs/licensing.md](../docs/licensing.md) |
| [`vendor_ci`](./vendor_ci) | Vendor release workflow for a private registry | [README](./vendor_ci/README.md) |

## Suggested order

1. Build `basic_sdk`.
2. Generate platform folders and build `consumer_app`.
3. Inspect `basic_sdk/dist/lib/example_sdk.dart` versus `basic_sdk/dist/kernel/flutter/example_sdk.dill`.
4. Run `server_side_sdk` to see the recommended boundary for sensitive logic.
5. Run the licensing example if the SDK needs entitlements.

Internal integration fixtures live under `test/fixtures/protected_sdk/`, not in `examples/`.
