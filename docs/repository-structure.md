# Repository Structure

```text
dart_sdk_protector/
├── README.md               # Project overview, architecture, and quickstart
├── SPECS.md                # Comprehensive technical and product specification
├── PLANS.md                # Milestone breakdown and implementation roadmap
├── PLAN_PROGRESS.md        # Phase status and progress log
├── CONSTRAINTS.md          # Technical, security, and operational boundaries
├── docs/
│   ├── quickstart.md
│   ├── configuration.md
│   ├── publishing.md
│   ├── consumer-integration.md
│   ├── licensing.md
│   ├── troubleshooting.md
│   ├── versioning.md
│   ├── ci.md
│   ├── protection.md
│   ├── feasibility.md
│   ├── stock-build-integration.md
│   ├── aot-independent-libraries.md
│   ├── web-strategy.md
│   ├── pure-dart-strategy.md
│   ├── roadmap.md
│   └── repository-structure.md
├── examples/
│   ├── README.md           # Example catalog and suggested order
│   ├── basic_sdk/          # Protected SDK with public/private split
│   ├── consumer_app/       # Flutter app consuming the protected SDK
│   ├── server_side_sdk/    # Thin client with server-side business logic
│   └── licensing/          # Reference license client/server example
├── tool/
│   └── patches/            # Proposed Flutter tool patch
├── lib/
│   └── src/                # CLI, API analyzer, kernel, packaging, consumer, licensing
├── test/                   # Unit and integration tests
└── spikes/
    ├── vendor_sdk/         # Sample vendor SDK with secret logic
    ├── dist_sdk/           # Packaged SDK (stubs + compiled kernel)
    ├── consumer_app/       # Sample Flutter application consuming the SDK
    └── scripts/            # Compiler driver scripts and starter proxies
```

## Directory roles

- `docs/` contains all written guides, research reports, and decisions.
- `examples/` contains runnable vendor, consumer, server-side, and licensing examples.
- `spikes/` contains the feasibility artifacts, sample vendor SDK, packaged SDK, and consumer app.
- `tool/` contains patch proposals and development helpers.
- `lib/src/` contains the CLI, analyzer, kernel compiler, packager, consumer integration, and optional licensing contract.
- `test/` mirrors the library areas and includes end-to-end integration tests.
